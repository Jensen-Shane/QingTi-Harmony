# 轻题（HarmonyOS 原生版）

<img src="AppScope/resources/base/media/app_icon.png" width="128" align="right" alt="轻题应用图标" />

一款面向个人自用的原生鸿蒙离线刷题应用：ArkTS / ArkUI 直接开发，零联网、无账号、无广告、不申请网络权限，题库与做题记录全部保存在本机。

- 当前版本：**0.2.5**（versionCode 7）
- 包名：`com.jensen.quiz`
- 系统要求：HarmonyOS 7（API 26，`compatibleSdkVersion 26.0.0`）
- 主力适配：华为 Pura 80 Pro（设备 LMR-AL00，手机竖屏）
- 技术栈：ArkTS + ArkUI 原生组件 + 系统关系型数据库；无第三方依赖
- 开源协议：Apache License 2.0
- Android 版：[Jensen-Shane/QingTi](https://github.com/Jensen-Shane/QingTi)

## 功能

- **多种题型**：单选、多选、判断、填空、解答/计算（主观题）。
- **题库导入**：单个 `.md` 或 `.zip`（一个 `.md` + 可选 `images/`）导入；先校验再预览，出错不入库。
- **原生离线渲染**：Markdown、LaTeX 数学公式、GFM 表格、图片均在应用内原生排版，不使用 WebView。
- **练习模式**：章节练习、随机练习、错题本、收藏夹、草稿纸、答题卡、目录与完成页；多选题支持一键全选 / 取消全选，支持左右滑动切换题目，返回题库时保留原章节浏览位置。
- **模拟考试**：按范围、题量、乱序、限时组卷；倒计时、自动交卷、客观题判分、解答/计算题逐题自评、成绩页与逐题回顾；多选题支持全选 / 取消全选，支持左右滑动切换题目。
- **背题模式**：直接浏览题目与答案解析，不计入统计。
- **学习统计**：累计作答、总正确率、错题本、收藏汇总，14 天每日做题柱状图，题库与章节正确率。
- **设置**：外观模式（跟随系统 / 浅色 / 深色）、6 套配色主题（晴空蓝 / 松石青 / 森野绿 / 落日橙 / 烟霞紫 / 绯樱粉）、字号（小 / 标准 / 大 / 超大）、即时判题、答对后自动下一题（可开关）、错题做对后自动移出。
- **题库管理**：支持删除已导入题库，同时清理题目、图片、错题、收藏与作答记录。
- **本地备份**：手动导出 / 导入恢复备份，zip 数据结构与 Android 版兼容（`data.json` + `banks/`）。
- **鸿蒙特性**：`HdsTabs` 悬浮标签栏、系统沉浸光感材质、深色模式状态栏联动、按 HarmonyOS Design 统一管理的页面层级转场、切题动画、弹窗与展开动效及系统按压反馈，保留系统原生页面切换与返回手势。

## 题库格式与示例

题库采用「带字段标记的中文 Markdown」，手写和转换都不易出错，格式与 Android 版完全一致：

- [题库 zip 制作流程](https://github.com/Jensen-Shane/QingTi/blob/main/docs/题库zip制作流程.md)
- [题库导入格式制作报告](https://github.com/Jensen-Shane/QingTi/blob/main/docs/题库导入格式制作报告.md)
- [AI 制作技能](skills/qingti-bank-zip/SKILL.md)（题库 `.zip` 制作 Skill，与 Android 版共用，含模板、完整格式规范与离线校验打包脚本）
- [交通工程学示例题库](https://github.com/Jensen-Shane/QingTi/blob/main/examples/交通工程学_示例题库.zip)
- [测量学示例题库](https://github.com/Jensen-Shane/QingTi/blob/main/examples/测量学_示例题库.zip)

最小 `.zip` 结构：

```text
交通工程学_示例题库.zip
├── 交通工程学_示例题库.md
└── images/              # 可选，题目引用的图片
```

## 构建

用 DevEco Studio 打开本目录并同步即可。`build-profile.json5` 中的 `signingConfigs` 为本地个人签名配置，不提交到仓库；首次构建时在 DevEco Studio 中开启自动签名或配置自己的签名即可。

命令行构建（需先配置好本地签名）：

```powershell
$devroot = "<DevEco Studio 安装目录>"
$env:DEVECO_SDK_HOME = "$devroot\sdk"
$env:NODE_HOME = "$devroot\tools\node"
$env:JAVA_HOME = "$devroot\jbr"
$env:Path = "$devroot\jbr\bin;$devroot\tools\hvigor\bin;$devroot\tools\ohpm\bin;$devroot\tools\node;" + $env:Path
hvigorw.bat assembleHap --mode module -p product=default -p buildMode=debug --no-daemon
```

构建产物位于 `entry/build/default/outputs/default/entry-default-signed.hap`。

## 安装

- 手机开启开发者模式与 USB 调试后，执行 `hdc install entry-default-signed.hap`（或 `hdc -t <设备序列号> install -r <hap>`）。
- 也可以从 [Releases](https://github.com/Jensen-Shane/QingTi-Harmony/releases) 下载已构建的签名 HAP（个人自用调试签名，仅保证与本人设备匹配）。

## 目录结构

```text
AppScope/                     应用级配置与图标
entry/src/main/ets/
  entryability/               应用入口、主题与窗口栏设置
  data/                       数据模型、数据库、设置、考试核心、备份恢复
  importer/                   题库导入、校验与增量更新
  render/                     Markdown / 公式 / 表格 / 图片原生渲染
  ui/                         首页、题库、练习、背题、考试、统计、设置等页面
  pages/Index.ets             根页面与 HdsTabs 导航
entry/src/main/resources/     资源与图标
skills/qingti-bank-zip/       题库 .zip 制作 Skill（模板、规范与校验打包脚本）
```

## 说明

- 公式、表格按原比例渲染，不随字号缩放，避免公式变形。
- 本项目为个人自用开源项目，供学习与自用参考；使用前请自行评估并承担刷题数据备份责任。
