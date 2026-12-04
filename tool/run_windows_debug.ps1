#Requires -Version 5.1
<#
.SYNOPSIS
    构建并启动 QuickEFI 的 Windows 桌面调试版本。

.DESCRIPTION
    适用于未开启 Windows「开发人员模式」、且 Visual Studio 未安装
    “使用 C++ 的桌面开发”工作负载的环境：使用 NMake 生成器 + 便携版
    CMake 直接构建 windows/ 工程，不依赖 `flutter run -d windows` 的
    Visual Studio 组件检测。

    流程：定位工具链 -> 补齐插件目录联接 -> CMake 配置（按需）
          -> 增量编译 -> 安装运行时文件 -> 启动应用。

.PARAMETER BuildOnly
    只构建并安装，不启动应用。

.PARAMETER Wait
    启动后等待应用退出（用于 IDE 的 F5 运行会话保持“运行中”）。

.PARAMETER Reconfigure
    强制重新执行 CMake 配置（修改 CMakeLists.txt 后使用）。

.PARAMETER Configuration
    构建类型：Debug（默认）/ Profile / Release。

.PARAMETER FlutterRoot
    手动指定 Flutter SDK 路径。

.PARAMETER CMakeExe
    手动指定 cmake.exe 路径。

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File tool\run_windows_debug.ps1

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File tool\run_windows_debug.ps1 -BuildOnly
#>
[CmdletBinding()]
param(
    [switch]$BuildOnly,
    [switch]$Wait,
    [switch]$Reconfigure,
    [ValidateSet('Debug', 'Profile', 'Release')]
    [string]$Configuration = 'Debug',
    [string]$FlutterRoot = '',
    [string]$CMakeExe = ''
)

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$buildDir = Join-Path $repoRoot 'build\windows\x64'
$exeName = 'quickefi.exe'
$exePath = Join-Path $buildDir "runner\$exeName"

function Write-Step {
    param([string]$Message)
    Write-Host ''
    Write-Host "==> $Message" -ForegroundColor Cyan
}

function Write-Info {
    param([string]$Message)
    Write-Host "    $Message" -ForegroundColor DarkGray
}

function Write-Fail {
    param([string]$Message)
    Write-Host "!!  $Message" -ForegroundColor Red
}

function Resolve-FlutterRoot {
    param([string]$Explicit)

    $candidates = @()
    if ($Explicit) { $candidates += $Explicit }
    if ($env:FLUTTER_ROOT) { $candidates += $env:FLUTTER_ROOT }

    $command = Get-Command 'flutter' -ErrorAction SilentlyContinue
    if ($command -and $command.Source) {
        $candidates += (Split-Path -Parent (Split-Path -Parent $command.Source))
    }

    $candidates += 'D:\APPS\flutter'
    $candidates += 'C:\src\flutter'

    foreach ($candidate in $candidates) {
        if ($candidate -and (Test-Path (Join-Path $candidate 'bin\flutter.bat'))) {
            return (Resolve-Path $candidate).Path
        }
    }
    return $null
}

function Resolve-CMakeExe {
    param([string]$Explicit)

    $candidates = @()
    if ($Explicit) { $candidates += $Explicit }

    $command = Get-Command 'cmake' -ErrorAction SilentlyContinue
    if ($command -and $command.Source) { $candidates += $command.Source }

    $candidates += 'D:\APPS\cmake\bin\cmake.exe'
    $candidates += 'C:\Program Files\CMake\bin\cmake.exe'

    foreach ($candidate in $candidates) {
        if ($candidate -and (Test-Path $candidate)) {
            return (Resolve-Path $candidate).Path
        }
    }
    return $null
}

function Resolve-VisualStudio {
    $candidates = @()

    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    if (Test-Path $vswhere) {
        $found = & $vswhere -latest -products * -property installationPath 2>$null
        $candidates += @($found)
    }

    $candidates += @(
        'C:\Program Files\Microsoft Visual Studio\2022\Enterprise',
        'C:\Program Files\Microsoft Visual Studio\2022\Professional',
        'C:\Program Files\Microsoft Visual Studio\2022\Community',
        'C:\Program Files\Microsoft Visual Studio\2022\BuildTools',
        'C:\Program Files (x86)\Microsoft Visual Studio\2019\BuildTools',
        'C:\Program Files (x86)\Microsoft Visual Studio\2019\Community'
    )

    foreach ($candidate in $candidates) {
        if (-not $candidate) { continue }
        $trimmed = "$candidate".Trim()
        if ($trimmed -and (Test-Path (Join-Path $trimmed 'VC\Tools\MSVC'))) {
            return $trimmed
        }
    }
    return $null
}

function Resolve-WindowsSdk {
    $roots = @()

    foreach ($key in @(
            'HKLM:\SOFTWARE\Microsoft\Windows Kits\Installed Roots',
            'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows Kits\Installed Roots')) {
        try {
            $value = (Get-ItemProperty -Path $key -Name 'KitsRoot10' -ErrorAction Stop).KitsRoot10
            if ($value) { $roots += $value.TrimEnd('\') }
        } catch {
            # 注册表项不存在时忽略
        }
    }

    $roots += 'C:\Program Files (x86)\Windows Kits\10'

    foreach ($root in $roots) {
        $libRoot = Join-Path $root 'Lib'
        if (-not (Test-Path $libRoot)) { continue }

        $version = Get-ChildItem $libRoot -Directory |
            Where-Object { $_.Name -match '^\d+\.\d+\.\d+' -and (Test-Path (Join-Path $_.FullName 'um\x64')) } |
            Sort-Object { [version]$_.Name } |
            Select-Object -Last 1

        if ($version) {
            return @{ Root = $root; Version = $version.Name }
        }
    }
    return $null
}

# 统一成小写、正斜杠，便于比较 CMake/Flutter 生成文件里写死的路径
function ConvertTo-ComparablePath {
    param([string]$Text)
    if (-not $Text) { return '' }
    return $Text.Replace('\\', '/').Replace('\', '/').ToLowerInvariant()
}

Write-Host "QuickEFI Windows $Configuration" -ForegroundColor White

Write-Step '定位构建工具链'

$flutterRoot = Resolve-FlutterRoot $FlutterRoot
if (-not $flutterRoot) {
    Write-Fail '未找到 Flutter SDK：请设置 FLUTTER_ROOT 或传入 -FlutterRoot <路径>'
    exit 1
}

$cmakePath = Resolve-CMakeExe $CMakeExe
if (-not $cmakePath) {
    Write-Fail '未找到 cmake.exe：请安装 CMake，或把便携版放到 D:\APPS\cmake\bin'
    exit 1
}

$vsRoot = Resolve-VisualStudio
if (-not $vsRoot) {
    Write-Fail '未找到包含 MSVC 工具的 Visual Studio 安装'
    exit 1
}

$msvcRoot = Get-ChildItem (Join-Path $vsRoot 'VC\Tools\MSVC') -Directory |
    Where-Object { $_.Name -match '^\d+\.\d+\.\d+' } |
    Sort-Object { [version]$_.Name } |
    Select-Object -Last 1
if (-not $msvcRoot) {
    Write-Fail "未找到 MSVC 工具集：$vsRoot\VC\Tools\MSVC"
    exit 1
}

$hostArch = 'bin\Hostx64\x64'
if (-not (Test-Path (Join-Path $msvcRoot.FullName "$hostArch\cl.exe"))) {
    $hostArch = 'bin\Hostx86\x64'
}
if (-not (Test-Path (Join-Path $msvcRoot.FullName "$hostArch\cl.exe"))) {
    Write-Fail "未找到 cl.exe：$($msvcRoot.FullName)\$hostArch"
    exit 1
}

$sdk = Resolve-WindowsSdk
if (-not $sdk) {
    Write-Fail '未找到 Windows 10 SDK'
    exit 1
}

$msvcDir = $msvcRoot.FullName
$sdkRoot = $sdk.Root
$sdkVersion = $sdk.Version
$sdkBin = Join-Path $sdkRoot "bin\$sdkVersion\x64"

Write-Info "Flutter : $flutterRoot"
Write-Info "CMake   : $cmakePath"
Write-Info "MSVC    : $msvcDir"
Write-Info "SDK     : $sdkRoot ($sdkVersion)"

# 让 cl.exe / link.exe / nmake.exe / rc.exe 及其依赖库在当前进程内可见。
$env:FLUTTER_ROOT = $flutterRoot
$env:Path = @(
    (Split-Path -Parent $cmakePath)
    (Join-Path $msvcDir $hostArch)
    $sdkBin
    (Join-Path $flutterRoot 'bin')
    $env:Path
) -join ';'
$env:INCLUDE = @(
    (Join-Path $msvcDir 'include')
    (Join-Path $sdkRoot "Include\$sdkVersion\ucrt")
    (Join-Path $sdkRoot "Include\$sdkVersion\shared")
    (Join-Path $sdkRoot "Include\$sdkVersion\um")
    (Join-Path $sdkRoot "Include\$sdkVersion\winrt")
    (Join-Path $sdkRoot "Include\$sdkVersion\cppwinrt")
) -join ';'
$env:LIB = @(
    (Join-Path $msvcDir 'lib\x64')
    (Join-Path $sdkRoot "Lib\$sdkVersion\ucrt\x64")
    (Join-Path $sdkRoot "Lib\$sdkVersion\um\x64")
) -join ';'

Write-Step '检查 Flutter 生成配置'

$generatedConfig = Join-Path $repoRoot 'windows\flutter\ephemeral\generated_config.cmake'
$depsFile = Join-Path $repoRoot '.flutter-plugins-dependencies'
$linkRoot = Join-Path $repoRoot 'windows\flutter\ephemeral\.plugin_symlinks'

# generated_config.cmake 由 flutter build 写入，里面写死了工程绝对路径；
# 工程目录改名或移动后必须重新生成，否则 flutter_assemble 会在旧路径上失败。
$configStale = $true
if (Test-Path $generatedConfig) {
    $configText = ConvertTo-ComparablePath (Get-Content -Path $generatedConfig -Raw -Encoding UTF8)
    $configStale = -not $configText.Contains((ConvertTo-ComparablePath $repoRoot))
}

if ($configStale) {
    Write-Info 'generated_config.cmake 缺失或指向旧路径，重新生成 Flutter 配置'
    Push-Location $repoRoot
    try {
        & (Join-Path $flutterRoot 'bin\flutter.bat') build windows "--$($Configuration.ToLowerInvariant())" --config-only
    } finally {
        Pop-Location
    }

    # 未安装 Visual Studio C++ 工作负载时，flutter 写完配置后仍会以非零码退出，
    # 因此这里以配置文件内容是否已更新为准。
    $regenerated = $false
    if (Test-Path $generatedConfig) {
        $configTextAfter = ConvertTo-ComparablePath (Get-Content -Path $generatedConfig -Raw -Encoding UTF8)
        $regenerated = $configTextAfter.Contains((ConvertTo-ComparablePath $repoRoot))
    }
    if (-not $regenerated) {
        Write-Fail '无法生成 windows/flutter/ephemeral/generated_config.cmake，请手动执行：flutter build windows --config-only'
        exit 1
    }
    Write-Info 'Flutter 配置已更新'
}

Write-Step '检查 Windows 插件目录联接'

if (Test-Path $depsFile) {
    $deps = Get-Content -Raw -Encoding UTF8 $depsFile | ConvertFrom-Json
    $plugins = @()
    if ($deps.plugins -and $deps.plugins.windows) { $plugins = @($deps.plugins.windows) }

    if ($plugins.Count -gt 0) {
        if (-not (Test-Path $linkRoot)) {
            New-Item -ItemType Directory -Path $linkRoot -Force | Out-Null
        }

        $created = 0
        foreach ($plugin in $plugins) {
            $link = Join-Path $linkRoot $plugin.name
            if (Test-Path $link) { continue }
            if (-not (Test-Path $plugin.path)) {
                Write-Fail "插件目录不存在：$($plugin.name) -> $($plugin.path)"
                exit 1
            }
            New-Item -ItemType Junction -Path $link -Target $plugin.path | Out-Null
            $created++
        }
        Write-Info "共 $($plugins.Count) 个 Windows 插件，新建联接 $created 个"
    }
} else {
    Write-Info '未找到 .flutter-plugins-dependencies，跳过（请确认已执行 flutter pub get）'
}

Write-Step "停止正在运行的 $exeName"

$running = @(Get-Process -Name 'quickefi' -ErrorAction SilentlyContinue)
if ($running.Count -gt 0) {
    foreach ($process in $running) {
        try {
            $process.Kill()
            $process.WaitForExit(3000) | Out-Null
        } catch { }
    }
    $remaining = @(Get-Process -Name 'quickefi' -ErrorAction SilentlyContinue)
    if ($remaining.Count -gt 0) {
        # 应用清单要求管理员权限，普通权限无法结束提权实例，改为提权结束。
        Write-Info '检测到管理员权限实例，正在请求提权结束'
        try {
            Start-Process -FilePath 'powershell.exe' -Verb RunAs -Wait -ArgumentList @(
                '-NoProfile',
                '-ExecutionPolicy', 'Bypass',
                '-Command',
                "Get-Process -Name 'quickefi' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue"
            )
        } catch {
            Write-Fail "无法结束旧实例，请先手动关闭应用：$($_.Exception.Message)"
            exit 1
        }
        Start-Sleep -Milliseconds 500
        $remaining = @(Get-Process -Name 'quickefi' -ErrorAction SilentlyContinue)
    }
    if ($remaining.Count -gt 0) {
        Write-Fail "仍有 $($remaining.Count) 个实例在运行，无法替换 $exeName"
        exit 1
    }
    Write-Info "已停止 $($running.Count) 个旧进程"
} else {
    Write-Info '没有运行中的实例'
}

$cacheFile = Join-Path $buildDir 'CMakeCache.txt'
$markerFile = Join-Path $buildDir '.quickefi-build-root'
$depsDir = Join-Path $buildDir '_deps'

# CMake 的生成物里写死了绝对路径，工程目录被改名或移动后旧构建目录必然失效
# （报错形如 “current CMakeCache.txt directory ... is different”）。
# 标记文件记录上次配置时的工程路径，缺失或不一致即判定为失效并重建。
$cachedRoot = ''
if (Test-Path $markerFile) {
    $cachedRoot = (Get-Content -Path $markerFile -Raw -Encoding UTF8).Trim()
}
$cacheStale = (Test-Path $buildDir) -and (($cachedRoot -ne $repoRoot) -or $configStale)

if ($cacheStale) {
    Write-Step '清理失效的 CMake 缓存'
    Write-Info '构建目录记录的工程路径与当前不一致，将重新配置并编译'

    if (-not $buildDir.StartsWith($repoRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
        Write-Fail "构建目录不在工程内，拒绝自动清理：$buildDir"
        exit 1
    }

    Get-ChildItem $buildDir -Force |
        Where-Object { $_.Name -ne '_deps' } |
        Remove-Item -Recurse -Force -ErrorAction SilentlyContinue

    # 依赖目录（FetchContent 等）同样写死了路径，清掉缓存但保留已下载的文件
    if (Test-Path $depsDir) {
        foreach ($dep in Get-ChildItem $depsDir -Directory -Force) {
            Remove-Item (Join-Path $dep.FullName 'CMakeCache.txt') -Force -ErrorAction SilentlyContinue
            Remove-Item (Join-Path $dep.FullName 'CMakeFiles') -Recurse -Force -ErrorAction SilentlyContinue
        }
        Write-Info '已保留 _deps 中下载好的依赖，无需重新下载'
    }
}

if ($Reconfigure -or $cacheStale -or -not (Test-Path $cacheFile)) {
    Write-Step '配置 CMake 工程'
    if (-not (Test-Path $buildDir)) {
        New-Item -ItemType Directory -Path $buildDir -Force | Out-Null
    }

    & $cmakePath -S (Join-Path $repoRoot 'windows') -B $buildDir `
        -G 'NMake Makefiles' `
        "-DCMAKE_BUILD_TYPE=$Configuration" `
        -DFLUTTER_TARGET_PLATFORM=windows-x64

    if ($LASTEXITCODE -ne 0) {
        Write-Fail 'CMake 配置失败'
        exit 1
    }

    Set-Content -Path $markerFile -Value $repoRoot -Encoding UTF8
}

Write-Step "编译 ($Configuration)"

$stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
& $cmakePath --build $buildDir
$buildExitCode = $LASTEXITCODE
$stopwatch.Stop()

if ($buildExitCode -ne 0) {
    Write-Fail '编译失败，请查看上方错误输出'
    exit $buildExitCode
}
Write-Info ("编译完成，用时 {0:N1} 秒" -f $stopwatch.Elapsed.TotalSeconds)

Write-Step '安装运行时文件'

& $cmakePath --install $buildDir
if ($LASTEXITCODE -ne 0) {
    Write-Fail '安装运行时文件失败'
    exit 1
}

if ($BuildOnly) {
    Write-Step '构建完成'
    Write-Info $exePath
    exit 0
}

if (-not (Test-Path $exePath)) {
    Write-Fail "未找到可执行文件：$exePath"
    exit 1
}

Write-Step "启动 $exeName"

try {
    # 清单要求管理员权限，这里由 Shell 弹出 UAC（或按系统策略静默提权）。
    Start-Process -FilePath $exePath -WorkingDirectory (Split-Path -Parent $exePath) | Out-Null
} catch {
    Write-Fail "启动失败（可能取消了管理员授权）：$($_.Exception.Message)"
    exit 1
}
Start-Sleep -Milliseconds 800

$started = Get-Process -Name 'quickefi' -ErrorAction SilentlyContinue
if (-not $started) {
    Write-Fail '进程未保持运行，请检查应用日志'
    exit 1
}

Write-Info "已启动，PID $($started[0].Id)"
Write-Info $exePath

if ($Wait) {
    Write-Info '关闭应用窗口后本次运行结束'
    try {
        Wait-Process -Id $started[0].Id -ErrorAction Stop
    } catch {
        # 普通权限可能无法等待提权进程，改为轮询。
        while (Get-Process -Id $started[0].Id -ErrorAction SilentlyContinue) {
            Start-Sleep -Seconds 1
        }
    }
    Write-Info '应用已退出'
    exit 0
}
