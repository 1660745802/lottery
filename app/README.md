# 票夹 · 彩票持仓账本

一个纯本地、离线优先的 Android App，用来记录自己买的双色球 / 大乐透，开奖后自动对奖并显示每张票的中奖金额。

## 功能

- **手动记账**：选号面板点选号码，支持复式、多注、倍数、大乐透追加、购买日期和备注；也可机选或粘贴 `01 02 03 04 05 06 + 07` 快速录入。
- **拍照记一笔**：拍一张彩票（或从相册选），由你自己配置的视觉模型读出彩种、期号、每注号码、倍数、追加和购买日期，识别结果先展示、可逐项修改再存入票夹。复式原样保留不拆注，多注一次拍全。
- **自动对奖**：进入 App 或下拉刷新时从官方公开接口拉取最新开奖结果（双色球 / 大乐透各 60 期），按超几何分布直接计算复式票的每一注，得到奖级与金额。
- **策略回测**：一次可拉 500 期真实历史（本地最多存 3000 期），逐期重放——第 N 期只用它之前 30 / 60 期的统计选号，再和真实开奖对奖。五种选号风格（均衡分布 / 热号跟随 / 冷号回补 / 长期遗漏 / 纯机选）跑同一段历史，和固定奖的理论期望对比，给出资金曲线、最大回撤、奖级分布。
- **开奖一览**：最新一期号码、奖池、销量、各奖级单注奖金，以及往期开奖。
- **统计**：净收益、投入、奖金、回本倍数、中奖率、奖级分布、近半年投入/奖金柱状图。
- **导入导出**：JSON 完整备份、CSV 表格（Excel 可打开），通过系统分享发送到微信/网盘，导入时自动去重合并。
- **更新检测**：启动时自动检查新版本（每 24 小时最多一次，可在设置里关闭），设置 → 关于 → 检查更新可手动查。发现新版弹出更新说明，一键跳浏览器下载对应架构 APK；同一版本点过「稍后再说」不再自动提示。优先 GitHub Releases API，失败时退回 jsDelivr 上的 `latest.json`（国内可直连）。
- **数据本地化**：所有记录保存在设备私有目录，不上传任何服务器；只有开奖号码来自公开接口，以及你主动发起的 AI 请求。

## AI 接口（自备 Key）

设置 → 智能助手 → AI 接口，填自己的 API Key。走 OpenAI 兼容的 `/chat/completions` 协议，内置预设：

| 服务商 | 视觉模型（拍照识别） |
| --- | --- |
| 智谱 GLM（推荐） | glm-4v-flash（免费） |
| 通义千问 | qwen-vl-max |
| Kimi | vision 预览版 |
| DeepSeek | 无视觉模型，不能用于拍照 |
| OpenAI | gpt-4o-mini |
| 自定义 / 本地 | 自填（如 Ollama、LM Studio） |

- 接口地址、模型名都能改，指向局域网自建服务也可以。
- **Key 只写在设备私有目录的 `settings.json`，不进 `ledger.json`，导出的备份文件里也没有 Key。**
- 拍照识别会把彩票照片发给你选的服务商；不想联网就别填 Key，记账、对奖、回测全部照常可用。
- 没配 Key 时，拍照入口会引导去设置。

### 策略回测

分析 → 回测：逐期重放真实历史，第 N 期只用它之前 30 / 60 期的统计选号，绝不使用未来数据。

- 五种风格：均衡分布（和值 / 奇偶 / 区间贴近历史常态）、热号跟随、冷号回补、长期遗漏、纯机选（基线）。
- 输出回报率、资金曲线、最大回撤、中奖期数、奖级分布，并对照固定奖理论期望（双色球每注 ¥0.49 / 24.3%）。
- 奖金按当期官方公告（含派奖）；带九等奖的大乐透旧期按旧规对奖。
- CLI：`dart run tool/backtest_cli.dart ssq 200 5 30`（彩种 期数 每期注数 窗口）。

## 彩种规则

| 彩种 | 选号 | 开奖 | 单价 |
| --- | --- | --- | --- |
| 双色球 | 6 红 (1-33) + 1 蓝 (1-16) | 周二 / 四 / 日 21:15 | 2 元 |
| 大乐透 | 5 前区 (1-35) + 2 后区 (1-12) | 周一 / 三 / 六 21:25 | 2 元，追加 3 元 |

- 双色球 6 个奖级、大乐透 7 个奖级（2026 年新规）；同时兼容带九等奖的大乐透旧期数据。
- 奖金额按当期官方公告计算，包含派奖；大乐透追加投注的一、二等奖按 80% 追加奖金计入。

## 数据来源

- 中国福利彩票发行管理中心：`cwl.gov.cn` 双色球开奖公告
- 中国体育彩票：`sporttery.cn` 大乐透历史开奖

均为官方公开接口，无需登录。

## 开发

```bash
flutter pub get
flutter test          # 85 个单元测试：奖级规则 / 复式计奖 / CSV / AI 协议 / 拍照解析 / 回测引擎 / 更新检测
flutter build apk --release
flutter build apk --release --split-per-abi   # 分架构小包
```

产物：`build/app/outputs/flutter-apk/app-release.apk`，分架构包为 `app-arm64-v8a-release.apk`（多数手机，18MB）和 `app-armeabi-v7a-release.apk`（旧机，16MB）。

### 本机打包注意事项

- `JAVA_HOME` 指向 JDK 17–21（Android Studio 自带的 JBR 即可）；过新的 JDK（如 25）Gradle 不支持。
- 国内网络设置 `FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn`，否则引擎 AAR 从 `download.flutter.io` 下载只有 ~30KB/s。
- `android/gradle/wrapper/gradle-wrapper.properties` 固定 Gradle 9.4.1；`android/app/build.gradle.kts` 的 `ndkVersion` 固定为 `30.0.14904198`（需先装该版本 NDK，或改成本机已装版本）。
- `pubspec.yaml` 用 `dependency_overrides: path_provider_android: 2.2.17` 绕开新版本引入的 `jni` 原生编译（会强制下载 NDK 28.2）。
- SDK Platform 36 若缺失，可从 `https://mirrors.cloud.tencent.com/AndroidSDK/platform-36_r02.zip` 下载后解压到 `$ANDROID_HOME/platforms/android-36`。
- 正式签名读 `android/key.properties`（`storeFile` / `storePassword` / `keyAlias` / `keyPassword`）。该文件与 `*.jks`、`*.keystore` 已 gitignore，**不要提交**；文件缺失时自动回落到 debug 签名，方便他人直接构建。

## 发布新版本

三处版本号必须一致（`test/updater_test.dart` 会校验前两者）：

1. `pubspec.yaml` 的 `version: x.y.z+n`
2. `lib/data/version.dart` 的 `kAppVersionFallback`（读不到安装包版本时的兜底）
3. 仓库根目录 `latest.json`（更新检测的国内备用源，`apkUrl` 指向该版 arm64 包）

然后 `flutter build apk --release --split-per-abi`，把三个 APK 传到 GitHub Release（tag `vx.y.z`）。
App 端优先读 Releases API 的 `assets`，自动挑 arm64 → universal → 任意 apk。

## 界面

深浅两套主题，**默认跟随系统**，设置 → 外观可强制浅色或深色：深色是「开奖夜」，浅色是暖纸色。票根式卡片（虚线 + 两侧缺口），命中号码实心高亮。

底部四个 Tab：

- **票夹**：净收益汇总 + 下一次开奖倒计时 + 待开奖 / 已中奖 / 全部筛选；右下角「记一笔」和相机。
- **开奖**：最新号码、奖池销量、奖级奖金表、往期列表。
- **分析**：分段切换「回测 / 战绩」——回测验证策略，战绩看自己的投入产出。
- **设置**：同步、外观、AI 接口与拍照、历史数据、导入导出、检查更新与自动检查开关。
