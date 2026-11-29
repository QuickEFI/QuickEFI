#Requires -Version 5.1
<#
.SYNOPSIS
    构建并启动 RapidEFI 的 Windows 桌面调试版本。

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
$exeName = 'rapidefi.exe'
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

Write-Host "RapidEFI Windows $Configuration" -ForegroundColor White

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

Write-Step '检查 Windows 插件目录联接'

$depsFile = Join-Path $repoRoot '.flutter-plugins-dependencies'
$linkRoot = Join-Path $repoRoot 'windows\flutter\ephemeral\.plugin_symlinks'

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

$generatedConfig = Join-Path $repoRoot 'windows\flutter\ephemeral\generated_config.cmake'
if (-not (Test-Path $generatedConfig)) {
    Write-Fail '缺少 windows/flutter/ephemeral/generated_config.cmake，请先执行 flutter pub get'
    exit 1
}

Write-Step "停止正在运行的 $exeName"

$running = @(Get-Process -Name 'rapidefi' -ErrorAction SilentlyContinue)
if ($running.Count -gt 0) {
    foreach ($process in $running) {
        try { $process.Kill() } catch { }
    }
    Start-Sleep -Milliseconds 500
    Write-Info "已停止 $($running.Count) 个旧进程"
} else {
    Write-Info '没有运行中的实例'
}

$cacheFile = Join-Path $buildDir 'CMakeCache.txt'
if ($Reconfigure -or -not (Test-Path $cacheFile)) {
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

Start-Process -FilePath $exePath -WorkingDirectory (Split-Path -Parent $exePath) | Out-Null
Start-Sleep -Milliseconds 800

$started = Get-Process -Name 'rapidefi' -ErrorAction SilentlyContinue
if (-not $started) {
    Write-Fail '进程未保持运行，请检查应用日志'
    exit 1
}

Write-Info "已启动，PID $($started[0].Id)"
Write-Info $exePath

if ($Wait) {
    Write-Info '关闭应用窗口后本次运行结束'
    Wait-Process -Id $started[0].Id -ErrorAction SilentlyContinue
    Write-Info '应用已退出'
    exit 0
}
