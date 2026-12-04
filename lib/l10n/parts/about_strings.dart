/// 关于页的原文词表；由 `L10n.s` 读取。
///
/// key 为中文原文，值按语言代码分组；未提供的语言回落到中文。
library;

/// 「遇到问题……」段落，与页面原文逐字一致。
const String _supportKey =
    '遇到问题可以先看「常见问题」；仍未解决时进 QQ 群交流，'
    '提问请附上硬件信息（可直接在硬件信息页点「复制」）。';

/// 「QuickEFI 的实现……」段落，与页面原文逐字一致。
const String _creditsKey =
    'QuickEFI 的实现离不开以下项目与文档，感谢所有维护者与社区贡献者：';

/// 许可证摘要段落，与页面原文逐字一致。
const String _licenseSummaryKey =
    'QuickEFI 是 RapidEFI 的 fork，按 AGPL-3.0 发布。'
    '你可以自由使用、修改和再分发，但修改后的源代码必须以 '
    'AGPL-3.0 公开，并保留原始版权与许可声明。'
    '本程序按“原样”提供，不提供任何明示或暗示的担保。';

/// 完整版权声明（含首尾换行），与页面原文逐字一致。
const String _copyrightNoticeKey =
    '\n版权所有（C）2024 JeoJay（上游 RapidEFI）\n\n'
    'QuickEFI 是 RapidEFI 的 fork，按 GNU Affero 通用公共许可证第 3 版'
    '（AGPL-3.0）发布。\n\n'
    '你可以自由使用、修改和再分发本程序，但必须：\n'
    '1. 保留原始版权与许可声明；\n'
    '2. 以 AGPL-3.0 分发修改后的源代码；\n'
    '3. 不额外增加限制性条款。\n\n'
    '上游项目：https://github.com/JeoJay127/RapidEFI-Tool\n'
    '免责声明：本程序按“原样”提供，不提供任何明示或暗示的担保。\n';

const Map<String, Map<String, String>> aboutStrings = {
  'zh': {
    '关于项目': '关于项目',
    '版本 {version}': '版本 {version}',
    '开源': '开源',
    '免费': '免费',
    '离线运行': '离线运行',
    '检测中…': '检测中…',
    '检测更新': '检测更新',
    '项目与帮助': '项目与帮助',
    _supportKey: _supportKey,
    '使用文档': '使用文档',
    '资源站': '资源站',
    '上游 RapidEFI': '上游 RapidEFI',
    'B 站': 'B 站',
    '成功案例': '成功案例',
    'QQ 群 {id}（一群）': 'QQ 群 {id}（一群）',
    'QQ 群 {id}（二群）': 'QQ 群 {id}（二群）',
    '参考项目与致谢': '参考项目与致谢',
    _creditsKey: _creditsKey,
    '国光黑苹果教程': '国光黑苹果教程',
    '许可证': '许可证',
    '收起': '收起',
    '展开': '展开',
    '查看完整许可证': '查看完整许可证',
    _licenseSummaryKey: _licenseSummaryKey,
    _copyrightNoticeKey: _copyrightNoticeKey,
    'GNU AGPL-3.0 许可证': 'GNU AGPL-3.0 许可证',
    '关闭': '关闭',
    '许可证文件缺失，请查看仓库根目录的 LICENSE 文件。':
        '许可证文件缺失，请查看仓库根目录的 LICENSE 文件。',
    '已复制 QQ 群号 {id}': '已复制 QQ 群号 {id}',
  },
  'zh_Hant': {
    '关于项目': '關於專案',
    '版本 {version}': '版本 {version}',
    '开源': '開源',
    '免费': '免費',
    '离线运行': '離線執行',
    '检测中…': '偵測中…',
    '检测更新': '檢查更新',
    '项目与帮助': '專案與說明',
    _supportKey: '遇到問題可以先看「常見問題」；仍未解決時進 QQ 群交流，'
        '提問請附上硬體資訊（可直接在硬體資訊頁點「複製」）。',
    '使用文档': '使用文件',
    '资源站': '資源站',
    '上游 RapidEFI': '上游 RapidEFI',
    'B 站': 'B 站',
    '成功案例': '成功案例',
    'QQ 群 {id}（一群）': 'QQ 群 {id}（一群）',
    'QQ 群 {id}（二群）': 'QQ 群 {id}（二群）',
    '参考项目与致谢': '參考專案與致謝',
    _creditsKey: 'QuickEFI 的實作離不開以下專案與文件，感謝所有維護者與社群貢獻者：',
    '国光黑苹果教程': '國光黑蘋果教學',
    '许可证': '授權條款',
    '收起': '收合',
    '展开': '展開',
    '查看完整许可证': '檢視完整授權條款',
    _licenseSummaryKey: 'QuickEFI 是 RapidEFI 的 fork，依 AGPL-3.0 發布。'
        '你可以自由使用、修改和再散布，但修改後的原始碼必須以 '
        'AGPL-3.0 公開，並保留原始著作權與授權聲明。'
        '本程式依「現狀」提供，不提供任何明示或默示的擔保。',
    _copyrightNoticeKey: '\n版權所有（C）2024 JeoJay（上游 RapidEFI）\n\n'
        'QuickEFI 是 RapidEFI 的 fork，依 GNU Affero 通用公共授權條款第 3 版'
        '（AGPL-3.0）發布。\n\n'
        '你可以自由使用、修改和再散布本程式，但必須：\n'
        '1. 保留原始著作權與授權聲明；\n'
        '2. 以 AGPL-3.0 散布修改後的原始碼；\n'
        '3. 不額外增加限制性條款。\n\n'
        '上游專案：https://github.com/JeoJay127/RapidEFI-Tool\n'
        '免責聲明：本程式依「現狀」提供，不提供任何明示或默示的擔保。\n',
    'GNU AGPL-3.0 许可证': 'GNU AGPL-3.0 授權條款',
    '关闭': '關閉',
    '许可证文件缺失，请查看仓库根目录的 LICENSE 文件。':
        '授權條款檔案遺失，請查看儲存庫根目錄的 LICENSE 檔案。',
    '已复制 QQ 群号 {id}': '已複製 QQ 群號 {id}',
  },
  'en': {
    '关于项目': 'About this project',
    '版本 {version}': 'Version {version}',
    '开源': 'Open source',
    '免费': 'Free',
    '离线运行': 'Works offline',
    '检测中…': 'Checking…',
    '检测更新': 'Check for updates',
    '项目与帮助': 'Project & help',
    _supportKey: 'If you run into problems, check the FAQ first. If that does not '
        'help, join the QQ group. When asking, please include your hardware '
        'details (you can click "Copy" on the Hardware page).',
    '使用文档': 'Documentation',
    '资源站': 'Resources',
    '上游 RapidEFI': 'Upstream RapidEFI',
    'B 站': 'Bilibili',
    '成功案例': 'Success stories',
    'QQ 群 {id}（一群）': 'QQ group {id} (group 1)',
    'QQ 群 {id}（二群）': 'QQ group {id} (group 2)',
    '参考项目与致谢': 'References & credits',
    _creditsKey: 'QuickEFI would not exist without the following projects and '
        'documentation. Thanks to all maintainers and community contributors:',
    '国光黑苹果教程': 'Guoguang Hackintosh guide',
    '许可证': 'License',
    '收起': 'Collapse',
    '展开': 'Expand',
    '查看完整许可证': 'View full license',
    _licenseSummaryKey: 'QuickEFI is a fork of RapidEFI and is released under '
        'AGPL-3.0. You may use, modify and redistribute it freely, but modified '
        'source code must be published under AGPL-3.0 and keep the original '
        'copyright and license notices. This program is provided "as is", '
        'without any express or implied warranty.',
    _copyrightNoticeKey: '\nCopyright (C) 2024 JeoJay (upstream RapidEFI)\n\n'
        'QuickEFI is a fork of RapidEFI, released under the GNU Affero General '
        'Public License version 3 (AGPL-3.0).\n\n'
        'You may use, modify and redistribute this program freely, but you must:\n'
        '1. keep the original copyright and license notices;\n'
        '2. distribute modified source code under AGPL-3.0;\n'
        '3. add no further restrictive terms.\n\n'
        'Upstream project: https://github.com/JeoJay127/RapidEFI-Tool\n'
        'Disclaimer: this program is provided "as is", without any express or '
        'implied warranty.\n',
    'GNU AGPL-3.0 许可证': 'GNU AGPL-3.0 License',
    '关闭': 'Close',
    '许可证文件缺失，请查看仓库根目录的 LICENSE 文件。': 'The license file is '
        'missing. Please see the LICENSE file in the repository root.',
    '已复制 QQ 群号 {id}': 'QQ group number {id} copied',
  },
  'ja': {
    '关于项目': 'このプロジェクトについて',
    '版本 {version}': 'バージョン {version}',
    '开源': 'オープンソース',
    '免费': '無料',
    '离线运行': 'オフラインで動作',
    '检测中…': '確認中…',
    '检测更新': 'アップデートを確認',
    '项目与帮助': 'プロジェクトとヘルプ',
    _supportKey: '問題が発生した場合は、まず「よくある質問」をご覧ください。'
        '解決しない場合は QQ グループにご参加ください。'
        '質問の際はハードウェア情報を添えてください'
        '（ハードウェア情報ページの「コピー」から取得できます）。',
    '使用文档': 'ドキュメント',
    '资源站': 'リソースサイト',
    '上游 RapidEFI': '上流 RapidEFI',
    'B 站': 'Bilibili',
    '成功案例': '成功事例',
    'QQ 群 {id}（一群）': 'QQ グループ {id}（1 群）',
    'QQ 群 {id}（二群）': 'QQ グループ {id}（2 群）',
    '参考项目与致谢': '参考プロジェクトと謝辞',
    _creditsKey: 'QuickEFI は以下のプロジェクトとドキュメントなしには実現できませんでした。'
        'すべてのメンテナーとコミュニティの貢献者に感謝します。',
    '国光黑苹果教程': '国光 Hackintosh チュートリアル',
    '许可证': 'ライセンス',
    '收起': '閉じる',
    '展开': '展開',
    '查看完整许可证': 'ライセンス全文を表示',
    _licenseSummaryKey: 'QuickEFI は RapidEFI の fork で、AGPL-3.0 で公開されています。'
        '自由に使用・改変・再配布できますが、改変後のソースコードは AGPL-3.0 で公開し、'
        '元の著作権とライセンス表示を保持する必要があります。'
        '本プログラムは「現状のまま」提供され、明示・黙示を問わずいかなる保証も行いません。',
    _copyrightNoticeKey: '\nCopyright (C) 2024 JeoJay（上流 RapidEFI）\n\n'
        'QuickEFI は RapidEFI の fork で、GNU Affero 一般公衆ライセンス第 3 版'
        '（AGPL-3.0）で公開されています。\n\n'
        '本プログラムは自由に使用・改変・再配布できますが、次の条件を守る必要があります：\n'
        '1. 元の著作権表示とライセンス表示を保持すること；\n'
        '2. 改変後のソースコードを AGPL-3.0 で配布すること；\n'
        '3. 追加の制限条項を設けないこと。\n\n'
        '上流プロジェクト：https://github.com/JeoJay127/RapidEFI-Tool\n'
        '免責事項：本プログラムは「現状のまま」提供され、'
        '明示・黙示を問わずいかなる保証も行いません。\n',
    'GNU AGPL-3.0 许可证': 'GNU AGPL-3.0 ライセンス',
    '关闭': '閉じる',
    '许可证文件缺失，请查看仓库根目录的 LICENSE 文件。':
        'ライセンスファイルが見つかりません。リポジトリのルートにある LICENSE ファイルを確認してください。',
    '已复制 QQ 群号 {id}': 'QQ グループ番号 {id} をコピーしました',
  },
  'ko': {
    '关于项目': '프로젝트 정보',
    '版本 {version}': '버전 {version}',
    '开源': '오픈 소스',
    '免费': '무료',
    '离线运行': '오프라인 실행',
    '检测中…': '확인 중…',
    '检测更新': '업데이트 확인',
    '项目与帮助': '프로젝트 및 도움말',
    _supportKey: '문제가 있으면 먼저 "자주 묻는 질문"을 확인하세요. '
        '해결되지 않으면 QQ 그룹에 참여하세요. '
        '질문할 때 하드웨어 정보를 함께 첨부해 주세요'
        '(하드웨어 정보 페이지에서 "복사"를 누르면 됩니다).',
    '使用文档': '문서',
    '资源站': '자료실',
    '上游 RapidEFI': '업스트림 RapidEFI',
    'B 站': 'Bilibili',
    '成功案例': '성공 사례',
    'QQ 群 {id}（一群）': 'QQ 그룹 {id}(1군)',
    'QQ 群 {id}（二群）': 'QQ 그룹 {id}(2군)',
    '参考项目与致谢': '참고 프로젝트 및 감사의 글',
    _creditsKey: 'QuickEFI는 다음 프로젝트와 문서가 없었다면 완성될 수 없었습니다. '
        '모든 유지 관리자와 커뮤니티 기여자에게 감사드립니다.',
    '国光黑苹果教程': 'Guoguang Hackintosh 튜토리얼',
    '许可证': '라이선스',
    '收起': '접기',
    '展开': '펼치기',
    '查看完整许可证': '전체 라이선스 보기',
    _licenseSummaryKey: 'QuickEFI는 RapidEFI의 포크이며 AGPL-3.0으로 배포됩니다. '
        '자유롭게 사용, 수정, 재배포할 수 있지만 수정된 소스 코드는 AGPL-3.0으로 공개하고 '
        '원래의 저작권 및 라이선스 고지를 유지해야 합니다. '
        '이 프로그램은 "있는 그대로" 제공되며, 명시적이든 묵시적이든 어떠한 보증도 하지 않습니다.',
    _copyrightNoticeKey: '\nCopyright (C) 2024 JeoJay(업스트림 RapidEFI)\n\n'
        'QuickEFI는 RapidEFI의 포크이며 GNU Affero 일반 공중 라이선스 제3판'
        '(AGPL-3.0)으로 배포됩니다.\n\n'
        '이 프로그램은 자유롭게 사용, 수정, 재배포할 수 있지만 다음을 지켜야 합니다:\n'
        '1. 원래의 저작권 및 라이선스 고지를 유지할 것\n'
        '2. 수정된 소스 코드를 AGPL-3.0으로 배포할 것\n'
        '3. 추가적인 제한 조항을 두지 말 것\n\n'
        '업스트림 프로젝트: https://github.com/JeoJay127/RapidEFI-Tool\n'
        '면책 조항: 이 프로그램은 "있는 그대로" 제공되며, '
        '명시적이든 묵시적이든 어떠한 보증도 하지 않습니다.\n',
    'GNU AGPL-3.0 许可证': 'GNU AGPL-3.0 라이선스',
    '关闭': '닫기',
    '许可证文件缺失，请查看仓库根目录的 LICENSE 文件。':
        '라이선스 파일이 없습니다. 저장소 루트의 LICENSE 파일을 확인하세요.',
    '已复制 QQ 群号 {id}': 'QQ 그룹 번호 {id}을(를) 복사했습니다',
  },
  'de': {
    '关于项目': 'Über das Projekt',
    '版本 {version}': 'Version {version}',
    '开源': 'Open Source',
    '免费': 'Kostenlos',
    '离线运行': 'Offline nutzbar',
    '检测中…': 'Prüfe…',
    '检测更新': 'Nach Updates suchen',
    '项目与帮助': 'Projekt & Hilfe',
    _supportKey: 'Bei Problemen schaue zuerst in die FAQ. Wenn das nicht hilft, '
        'komm in die QQ-Gruppe – bitte füge beim Fragen deine Hardwareangaben bei '
        '(auf der Hardware-Seite einfach auf „Kopieren“ klicken).',
    '使用文档': 'Dokumentation',
    '资源站': 'Ressourcen',
    '上游 RapidEFI': 'Upstream-RapidEFI',
    'B 站': 'Bilibili',
    '成功案例': 'Erfolgsgeschichten',
    'QQ 群 {id}（一群）': 'QQ-Gruppe {id} (Gruppe 1)',
    'QQ 群 {id}（二群）': 'QQ-Gruppe {id} (Gruppe 2)',
    '参考项目与致谢': 'Referenzen & Dank',
    _creditsKey: 'QuickEFI wäre ohne die folgenden Projekte und Dokumentationen '
        'nicht möglich. Danke an alle Maintainer und Beitragenden aus der Community:',
    '国光黑苹果教程': 'Guoguang-Hackintosh-Anleitung',
    '许可证': 'Lizenz',
    '收起': 'Einklappen',
    '展开': 'Ausklappen',
    '查看完整许可证': 'Vollständige Lizenz anzeigen',
    _licenseSummaryKey: 'QuickEFI ist ein Fork von RapidEFI und wird unter '
        'AGPL-3.0 veröffentlicht. Du darfst es frei nutzen, verändern und '
        'weitergeben, aber geänderter Quellcode muss unter AGPL-3.0 veröffentlicht '
        'werden und die ursprünglichen Urheberrechts- und Lizenzhinweise behalten. '
        'Dieses Programm wird „wie besehen“ bereitgestellt, ohne jegliche '
        'ausdrückliche oder stillschweigende Gewährleistung.',
    _copyrightNoticeKey: '\nCopyright (C) 2024 JeoJay (Upstream-RapidEFI)\n\n'
        'QuickEFI ist ein Fork von RapidEFI und wird unter der GNU Affero General '
        'Public License, Version 3 (AGPL-3.0), veröffentlicht.\n\n'
        'Du darfst dieses Programm frei nutzen, verändern und weitergeben, musst aber:\n'
        '1. die ursprünglichen Urheberrechts- und Lizenzhinweise beibehalten;\n'
        '2. geänderten Quellcode unter AGPL-3.0 verbreiten;\n'
        '3. keine zusätzlichen einschränkenden Bedingungen hinzufügen.\n\n'
        'Upstream-Projekt: https://github.com/JeoJay127/RapidEFI-Tool\n'
        'Haftungsausschluss: Dieses Programm wird „wie besehen“ bereitgestellt, '
        'ohne jegliche ausdrückliche oder stillschweigende Gewährleistung.\n',
    'GNU AGPL-3.0 许可证': 'GNU AGPL-3.0-Lizenz',
    '关闭': 'Schließen',
    '许可证文件缺失，请查看仓库根目录的 LICENSE 文件。': 'Die Lizenzdatei fehlt. '
        'Bitte sieh dir die LICENSE-Datei im Repository-Stammverzeichnis an.',
    '已复制 QQ 群号 {id}': 'QQ-Gruppennummer {id} kopiert',
  },
  'fr': {
    '关于项目': 'À propos du projet',
    '版本 {version}': 'Version {version}',
    '开源': 'Open source',
    '免费': 'Gratuit',
    '离线运行': 'Fonctionne hors ligne',
    '检测中…': 'Vérification…',
    '检测更新': 'Rechercher des mises à jour',
    '项目与帮助': 'Projet et aide',
    _supportKey: 'En cas de problème, consultez d’abord la FAQ. Si cela ne suffit '
        'pas, rejoignez le groupe QQ ; pensez à joindre les informations matérielles '
        '(cliquez sur « Copier » dans la page Matériel).',
    '使用文档': 'Documentation',
    '资源站': 'Ressources',
    '上游 RapidEFI': 'RapidEFI amont',
    'B 站': 'Bilibili',
    '成功案例': 'Réussites',
    'QQ 群 {id}（一群）': 'Groupe QQ {id} (groupe 1)',
    'QQ 群 {id}（二群）': 'Groupe QQ {id} (groupe 2)',
    '参考项目与致谢': 'Références et remerciements',
    _creditsKey: 'QuickEFI n’existerait pas sans les projets et documentations '
        'suivants. Merci à tous les mainteneurs et contributeurs de la communauté :',
    '国光黑苹果教程': 'Tutoriel Hackintosh de Guoguang',
    '许可证': 'Licence',
    '收起': 'Réduire',
    '展开': 'Développer',
    '查看完整许可证': 'Afficher la licence complète',
    _licenseSummaryKey: 'QuickEFI est un fork de RapidEFI, publié sous AGPL-3.0. '
        'Vous pouvez l’utiliser, le modifier et le redistribuer librement, mais le '
        'code source modifié doit être publié sous AGPL-3.0 et conserver les '
        'mentions de copyright et de licence d’origine. Ce programme est fourni '
        '« en l’état », sans aucune garantie expresse ou implicite.',
    _copyrightNoticeKey: '\nCopyright (C) 2024 JeoJay (RapidEFI amont)\n\n'
        'QuickEFI est un fork de RapidEFI, publié sous GNU Affero General Public '
        'License version 3 (AGPL-3.0).\n\n'
        'Vous pouvez utiliser, modifier et redistribuer ce programme librement, '
        'mais vous devez :\n'
        '1. conserver les mentions de copyright et de licence d’origine ;\n'
        '2. distribuer le code source modifié sous AGPL-3.0 ;\n'
        '3. ne pas ajouter de clauses restrictives supplémentaires.\n\n'
        'Projet amont : https://github.com/JeoJay127/RapidEFI-Tool\n'
        'Avertissement : ce programme est fourni « en l’état », sans garantie '
        'expresse ou implicite.\n',
    'GNU AGPL-3.0 许可证': 'Licence GNU AGPL-3.0',
    '关闭': 'Fermer',
    '许可证文件缺失，请查看仓库根目录的 LICENSE 文件。': 'Le fichier de licence est '
        'manquant. Consultez le fichier LICENSE à la racine du dépôt.',
    '已复制 QQ 群号 {id}': 'Numéro du groupe QQ {id} copié',
  },
  'it': {
    '关于项目': 'Informazioni sul progetto',
    '版本 {version}': 'Versione {version}',
    '开源': 'Open source',
    '免费': 'Gratuito',
    '离线运行': 'Funziona offline',
    '检测中…': 'Verifica in corso…',
    '检测更新': 'Controlla aggiornamenti',
    '项目与帮助': 'Progetto e assistenza',
    _supportKey: 'In caso di problemi, consulta prima le FAQ. Se non basta, '
        'unisciti al gruppo QQ: allega le informazioni hardware '
        '(puoi copiarle con «Copia» nella pagina Hardware).',
    '使用文档': 'Documentazione',
    '资源站': 'Risorse',
    '上游 RapidEFI': 'RapidEFI upstream',
    'B 站': 'Bilibili',
    '成功案例': 'Casi riusciti',
    'QQ 群 {id}（一群）': 'Gruppo QQ {id} (gruppo 1)',
    'QQ 群 {id}（二群）': 'Gruppo QQ {id} (gruppo 2)',
    '参考项目与致谢': 'Riferimenti e ringraziamenti',
    _creditsKey: 'QuickEFI non esisterebbe senza i seguenti progetti e '
        'documentazioni. Grazie a tutti i manutentori e ai contributori della comunità:',
    '国光黑苹果教程': 'Guida Hackintosh di Guoguang',
    '许可证': 'Licenza',
    '收起': 'Comprimi',
    '展开': 'Espandi',
    '查看完整许可证': 'Mostra licenza completa',
    _licenseSummaryKey: 'QuickEFI è un fork di RapidEFI, distribuito con licenza '
        'AGPL-3.0. Puoi usarlo, modificarlo e ridistribuirlo liberamente, ma il '
        'codice sorgente modificato deve essere pubblicato con AGPL-3.0 e mantenere '
        'le note originali di copyright e licenza. Questo programma è fornito '
        '«così com’è», senza alcuna garanzia esplicita o implicita.',
    _copyrightNoticeKey: '\nCopyright (C) 2024 JeoJay (RapidEFI upstream)\n\n'
        'QuickEFI è un fork di RapidEFI, distribuito con GNU Affero General Public '
        'License versione 3 (AGPL-3.0).\n\n'
        'Puoi usare, modificare e ridistribuire questo programma liberamente, ma devi:\n'
        '1. mantenere le note originali di copyright e licenza;\n'
        '2. distribuire il codice sorgente modificato con AGPL-3.0;\n'
        '3. non aggiungere clausole restrittive ulteriori.\n\n'
        'Progetto upstream: https://github.com/JeoJay127/RapidEFI-Tool\n'
        'Avvertenza: questo programma è fornito «così com’è», senza alcuna garanzia '
        'esplicita o implicita.\n',
    'GNU AGPL-3.0 许可证': 'Licenza GNU AGPL-3.0',
    '关闭': 'Chiudi',
    '许可证文件缺失，请查看仓库根目录的 LICENSE 文件。': 'Il file di licenza è '
        'mancante. Consulta il file LICENSE nella radice del repository.',
    '已复制 QQ 群号 {id}': 'Numero del gruppo QQ {id} copiato',
  },
  'es': {
    '关于项目': 'Acerca del proyecto',
    '版本 {version}': 'Versión {version}',
    '开源': 'Código abierto',
    '免费': 'Gratis',
    '离线运行': 'Funciona sin conexión',
    '检测中…': 'Comprobando…',
    '检测更新': 'Buscar actualizaciones',
    '项目与帮助': 'Proyecto y ayuda',
    _supportKey: 'Si tienes problemas, consulta primero las preguntas frecuentes. '
        'Si no se resuelve, únete al grupo de QQ; adjunta la información del '
        'hardware (puedes copiarla con «Copiar» en la página de hardware).',
    '使用文档': 'Documentación',
    '资源站': 'Recursos',
    '上游 RapidEFI': 'RapidEFI original',
    'B 站': 'Bilibili',
    '成功案例': 'Casos de éxito',
    'QQ 群 {id}（一群）': 'Grupo de QQ {id} (grupo 1)',
    'QQ 群 {id}（二群）': 'Grupo de QQ {id} (grupo 2)',
    '参考项目与致谢': 'Referencias y agradecimientos',
    _creditsKey: 'QuickEFI no sería posible sin los siguientes proyectos y '
        'documentaciones. Gracias a todos los mantenedores y colaboradores de la '
        'comunidad:',
    '国光黑苹果教程': 'Guía Hackintosh de Guoguang',
    '许可证': 'Licencia',
    '收起': 'Contraer',
    '展开': 'Expandir',
    '查看完整许可证': 'Ver licencia completa',
    _licenseSummaryKey: 'QuickEFI es un fork de RapidEFI, publicado bajo AGPL-3.0. '
        'Puedes usarlo, modificarlo y redistribuirlo libremente, pero el código '
        'fuente modificado debe publicarse bajo AGPL-3.0 y conservar los avisos '
        'originales de copyright y licencia. Este programa se ofrece «tal cual», '
        'sin garantía expresa ni implícita.',
    _copyrightNoticeKey: '\nCopyright (C) 2024 JeoJay (RapidEFI original)\n\n'
        'QuickEFI es un fork de RapidEFI, publicado bajo la GNU Affero General '
        'Public License versión 3 (AGPL-3.0).\n\n'
        'Puedes usar, modificar y redistribuir este programa libremente, pero debes:\n'
        '1. conservar los avisos originales de copyright y licencia;\n'
        '2. distribuir el código fuente modificado bajo AGPL-3.0;\n'
        '3. no añadir cláusulas restrictivas adicionales.\n\n'
        'Proyecto original: https://github.com/JeoJay127/RapidEFI-Tool\n'
        'Aviso legal: este programa se ofrece «tal cual», sin garantía expresa ni '
        'implícita.\n',
    'GNU AGPL-3.0 许可证': 'Licencia GNU AGPL-3.0',
    '关闭': 'Cerrar',
    '许可证文件缺失，请查看仓库根目录的 LICENSE 文件。': 'Falta el archivo de '
        'licencia. Consulta el archivo LICENSE en la raíz del repositorio.',
    '已复制 QQ 群号 {id}': 'Número de grupo de QQ {id} copiado',
  },
  'pt': {
    '关于项目': 'Sobre o projeto',
    '版本 {version}': 'Versão {version}',
    '开源': 'Código aberto',
    '免费': 'Gratuito',
    '离线运行': 'Funciona offline',
    '检测中…': 'Verificando…',
    '检测更新': 'Verificar atualizações',
    '项目与帮助': 'Projeto e ajuda',
    _supportKey: 'Se tiver problemas, consulte primeiro as perguntas frequentes. '
        'Se não resolver, entre no grupo do QQ; inclua as informações de hardware '
        '(use «Copiar» na página de hardware).',
    '使用文档': 'Documentação',
    '资源站': 'Recursos',
    '上游 RapidEFI': 'RapidEFI upstream',
    'B 站': 'Bilibili',
    '成功案例': 'Casos de sucesso',
    'QQ 群 {id}（一群）': 'Grupo do QQ {id} (grupo 1)',
    'QQ 群 {id}（二群）': 'Grupo do QQ {id} (grupo 2)',
    '参考项目与致谢': 'Referências e agradecimentos',
    _creditsKey: 'O QuickEFI não existiria sem os seguintes projetos e '
        'documentações. Obrigado a todos os mantenedores e contribuidores da '
        'comunidade:',
    '国光黑苹果教程': 'Guia Hackintosh do Guoguang',
    '许可证': 'Licença',
    '收起': 'Recolher',
    '展开': 'Expandir',
    '查看完整许可证': 'Ver licença completa',
    _licenseSummaryKey: 'O QuickEFI é um fork do RapidEFI, distribuído sob a '
        'AGPL-3.0. Você pode usá-lo, modificá-lo e redistribuí-lo livremente, mas o '
        'código-fonte modificado deve ser publicado sob a AGPL-3.0 e manter os '
        'avisos originais de copyright e licença. Este programa é fornecido '
        '«como está», sem qualquer garantia expressa ou implícita.',
    _copyrightNoticeKey: '\nCopyright (C) 2024 JeoJay (RapidEFI upstream)\n\n'
        'O QuickEFI é um fork do RapidEFI, distribuído sob a GNU Affero General '
        'Public License versão 3 (AGPL-3.0).\n\n'
        'Você pode usar, modificar e redistribuir este programa livremente, mas deve:\n'
        '1. manter os avisos originais de copyright e licença;\n'
        '2. distribuir o código-fonte modificado sob a AGPL-3.0;\n'
        '3. não adicionar cláusulas restritivas extras.\n\n'
        'Projeto upstream: https://github.com/JeoJay127/RapidEFI-Tool\n'
        'Aviso: este programa é fornecido «como está», sem qualquer garantia '
        'expressa ou implícita.\n',
    'GNU AGPL-3.0 许可证': 'Licença GNU AGPL-3.0',
    '关闭': 'Fechar',
    '许可证文件缺失，请查看仓库根目录的 LICENSE 文件。': 'O arquivo de licença está '
        'ausente. Consulte o arquivo LICENSE na raiz do repositório.',
    '已复制 QQ 群号 {id}': 'Número do grupo do QQ {id} copiado',
  },
  'ru': {
    '关于项目': 'О проекте',
    '版本 {version}': 'Версия {version}',
    '开源': 'Открытый код',
    '免费': 'Бесплатно',
    '离线运行': 'Работает офлайн',
    '检测中…': 'Проверка…',
    '检测更新': 'Проверить обновления',
    '项目与帮助': 'Проект и помощь',
    _supportKey: 'Если возникли проблемы, сначала загляните в «Частые вопросы». '
        'Если это не помогло, присоединяйтесь к группе QQ — при вопросе приложите '
        'сведения об оборудовании (их можно скопировать кнопкой «Копировать» на '
        'странице оборудования).',
    '使用文档': 'Документация',
    '资源站': 'Ресурсы',
    '上游 RapidEFI': 'Исходный RapidEFI',
    'B 站': 'Bilibili',
    '成功案例': 'Успешные сборки',
    'QQ 群 {id}（一群）': 'Группа QQ {id} (группа 1)',
    'QQ 群 {id}（二群）': 'Группа QQ {id} (группа 2)',
    '参考项目与致谢': 'Проекты и благодарности',
    _creditsKey: 'QuickEFI не существовал бы без перечисленных проектов и '
        'документации. Спасибо всем сопровождающим и участникам сообщества:',
    '国光黑苹果教程': 'Руководство Guoguang по Hackintosh',
    '许可证': 'Лицензия',
    '收起': 'Свернуть',
    '展开': 'Развернуть',
    '查看完整许可证': 'Показать полную лицензию',
    _licenseSummaryKey: 'QuickEFI — это форк RapidEFI, распространяемый по '
        'AGPL-3.0. Вы можете свободно использовать, изменять и распространять его, '
        'но изменённый исходный код должен публиковаться под AGPL-3.0 с сохранением '
        'исходных уведомлений об авторских правах и лицензии. Программа '
        'предоставляется «как есть», без каких-либо явных или подразумеваемых гарантий.',
    _copyrightNoticeKey: '\nCopyright (C) 2024 JeoJay (исходный RapidEFI)\n\n'
        'QuickEFI — это форк RapidEFI, распространяемый по GNU Affero General '
        'Public License версии 3 (AGPL-3.0).\n\n'
        'Вы можете свободно использовать, изменять и распространять эту программу, '
        'но обязаны:\n'
        '1. сохранить исходные уведомления об авторских правах и лицензии;\n'
        '2. распространять изменённый исходный код по AGPL-3.0;\n'
        '3. не добавлять дополнительных ограничительных условий.\n\n'
        'Исходный проект: https://github.com/JeoJay127/RapidEFI-Tool\n'
        'Отказ от гарантий: программа предоставляется «как есть», без каких-либо '
        'явных или подразумеваемых гарантий.\n',
    'GNU AGPL-3.0 许可证': 'Лицензия GNU AGPL-3.0',
    '关闭': 'Закрыть',
    '许可证文件缺失，请查看仓库根目录的 LICENSE 文件。': 'Файл лицензии отсутствует. '
        'См. файл LICENSE в корне репозитория.',
    '已复制 QQ 群号 {id}': 'Номер группы QQ {id} скопирован',
  },
  'ar': {
    '关于项目': 'حول المشروع',
    '版本 {version}': 'الإصدار {version}',
    '开源': 'مفتوح المصدر',
    '免费': 'مجاني',
    '离线运行': 'يعمل دون اتصال',
    '检测中…': 'جارٍ التحقق…',
    '检测更新': 'التحقق من التحديثات',
    '项目与帮助': 'المشروع والمساعدة',
    _supportKey: 'إذا واجهت مشكلة، فاطّلع أولًا على «الأسئلة الشائعة». وإن لم تُحل، '
        'انضم إلى مجموعة QQ، وأرفق معلومات العتاد عند السؤال '
        '(يمكنك نسخها من صفحة العتاد بزر «نسخ»).',
    '使用文档': 'الوثائق',
    '资源站': 'الموارد',
    '上游 RapidEFI': 'RapidEFI الأصلي',
    'B 站': 'Bilibili',
    '成功案例': 'حالات ناجحة',
    'QQ 群 {id}（一群）': 'مجموعة QQ {id} (المجموعة 1)',
    'QQ 群 {id}（二群）': 'مجموعة QQ {id} (المجموعة 2)',
    '参考项目与致谢': 'مراجع وشكر',
    _creditsKey: 'لم يكن QuickEFI ليرى النور دون المشاريع والوثائق التالية. '
        'شكرًا لكل المشرفين والمساهمين في المجتمع:',
    '国光黑苹果教程': 'دليل Guoguang لـ Hackintosh',
    '许可证': 'الترخيص',
    '收起': 'طي',
    '展开': 'توسيع',
    '查看完整许可证': 'عرض الترخيص الكامل',
    _licenseSummaryKey: 'QuickEFI هو fork من RapidEFI، يُنشر بموجب AGPL-3.0. '
        'يمكنك استخدامه وتعديله وإعادة توزيعه بحرية، لكن الشيفرة المصدرية المعدّلة '
        'يجب نشرها بموجب AGPL-3.0 مع الإبقاء على إشعارات حقوق النشر والترخيص الأصلية. '
        'يُقدَّم هذا البرنامج «كما هو» دون أي ضمان صريح أو ضمني.',
    _copyrightNoticeKey: '\nحقوق النشر (C) 2024 JeoJay (RapidEFI الأصلي)\n\n'
        'QuickEFI هو fork من RapidEFI، يُنشر بموجب رخصة GNU Affero العامة '
        'الإصدار 3 (AGPL-3.0).\n\n'
        'يمكنك استخدام هذا البرنامج وتعديله وإعادة توزيعه بحرية، لكن يجب عليك:\n'
        '1. الإبقاء على إشعارات حقوق النشر والترخيص الأصلية؛\n'
        '2. توزيع الشيفرة المصدرية المعدّلة بموجب AGPL-3.0؛\n'
        '3. عدم إضافة شروط تقييدية إضافية.\n\n'
        'المشروع الأصلي: https://github.com/JeoJay127/RapidEFI-Tool\n'
        'إخلاء المسؤولية: يُقدَّم هذا البرنامج «كما هو» دون أي ضمان صريح أو ضمني.\n',
    'GNU AGPL-3.0 许可证': 'ترخيص GNU AGPL-3.0',
    '关闭': 'إغلاق',
    '许可证文件缺失，请查看仓库根目录的 LICENSE 文件。':
        'ملف الترخيص مفقود. يُرجى مراجعة ملف LICENSE في جذر المستودع.',
    '已复制 QQ 群号 {id}': 'تم نسخ رقم مجموعة QQ {id}',
  },
};
