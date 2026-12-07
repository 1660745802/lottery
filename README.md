# 票夹 · 彩票持仓账本

一个**纯本地、离线优先**的 Android App，记录自己买的双色球 / 大乐透，开奖后自动对奖，每张票显示中奖金额。

不预测、不推荐、不追号——它只做一件事：**把你买过的票和真实开奖对上账**。

<p align="center">
  <img src="docs/screenshots/wallet-light.png" width="240">
  <img src="docs/screenshots/wallet-dark.png" width="240">
  <img src="docs/screenshots/backtest-light.png" width="240">
</p>

## 下载

到 [Releases](https://github.com/1660745802/lottery/releases/latest) 下载 APK：

| 包 | 大小 | 适用 |
| --- | --- | --- |
| `票夹-x.y.z-arm64.apk` | ~18MB | 2019 年后的绝大多数安卓手机，**推荐** |
| `票夹-x.y.z-armeabi-v7a.apk` | ~16MB | 很旧的 32 位手机 |
| `票夹-x.y.z-universal.apk` | ~52MB | 不确定机型时用这个 |

安装时允许「安装未知来源应用」即可。首次打开联网拉一次开奖，之后可离线使用。

## 功能

- **手动记账**：号码面板点选，支持复式、多注、倍数、大乐透追加、购买日期与备注；也能机选或粘贴 `01 02 03 04 05 06 + 07` 快速录入。
- **拍照记一笔**：拍一张彩票，由**你自己配置**的视觉模型读出彩种、期号、每注号码、倍数、追加、购买日期；识别结果先展示、可逐项改，再存入票夹。
- **自动对奖**：从福彩 / 体彩官方公开接口拉开奖，按超几何分布直接算复式票的每一注，给出奖级与金额（含派奖、大乐透追加）。
- **开奖一览**：最新号码、奖池、销量、各奖级单注奖金、往期列表。
- **战绩统计**：净收益、回本倍数、中奖率、奖级分布、近半年投入 / 奖金。
- **策略回测**：拉最多 500 期真实历史逐期重放，验证「选号法」到底有没有用（见下）。
- **导入导出**：JSON 完整备份 + CSV（Excel 可开），系统分享到微信 / 网盘；导入自动去重合并。
- **深浅双主题**：默认跟随系统，也可强制浅色 / 深色。
- **更新检测**：启动时自动查一次新版本（可关闭），也能在设置里手动检查；发现新版直接跳浏览器下载对应架构的 APK。

<p align="center">
  <img src="docs/screenshots/draws-light.png" width="240">
  <img src="docs/screenshots/stats-light.png" width="240">
  <img src="docs/screenshots/settings-light.png" width="240">
</p>

## 为什么没有「预测」功能

早期版本做过选号参考（本地统计 + AI）。后来用真实历史做了回测，结论很干脆：**纯机选不输给任何一种「有依据」的选号法**。

最近 100 期双色球、每期 5 注、统计窗口 30 期：

| 策略 | 回报率 |
| --- | --- |
| 均衡分布（和值 / 奇偶 / 区间贴近历史常态） | 18.0% |
| 热号跟随 | 19.0% |
| 冷号回补 | 20.0% |
| 长期遗漏 | 20.5% |
| **纯机选（基线）** | **21.0%** |

固定奖的理论期望是 24.3%（每注 ¥0.49，不含一二等奖，超几何精确计算）。各策略之间 3 个百分点的差距完全在抽样噪声内，换一段历史排名就变。

所以预测入口删掉了，只保留**回测**：它不告诉你买什么，只让你亲手验证这件事。回测口径：第 N 期只用它之前 30 / 60 期的统计，绝不偷看未来；奖金按当期官方公告（含派奖），2026 年前的大乐透按九奖级旧规对奖。

## 隐私

- 所有票据存在设备私有目录，**不上传任何服务器**，没有账号、没有统计埋点。
- 只有两类联网：① 拉官方开奖号码；② 你主动发起的拍照识别请求（发给你自己选的服务商）。
- API Key 只写在设备私有目录的 `settings.json`，**不进账本、不进导出的备份文件**。
- 不填 Key 也能用：记账、对奖、统计、回测全部照常。

## 彩种规则

| 彩种 | 选号 | 开奖 | 单价 |
| --- | --- | --- | --- |
| 双色球 | 6 红 (1-33) + 1 蓝 (1-16) | 周二 / 四 / 日 21:15 | 2 元 |
| 大乐透 | 5 前区 (1-35) + 2 后区 (1-12) | 周一 / 三 / 六 21:25 | 2 元，追加 3 元 |

双色球 6 个奖级、大乐透 7 个奖级（2026 年新规），同时兼容带九等奖的大乐透旧期数据。

数据来源：中国福利彩票发行管理中心 `cwl.gov.cn`、中国体育彩票 `sporttery.cn`，均为公开接口，无需登录。

## 开发

Flutter 3.44 / Dart 3.12，源码在 [`app/`](app/)。

```bash
cd app
flutter pub get
flutter test                                    # 85 个单元测试
flutter build apk --release --split-per-abi     # 分架构包
dart run tool/backtest_cli.dart ssq 200 5 30    # 命令行回测：彩种 期数 每期注数 窗口
```

仓库结构：

```
app/            Flutter 工程（lib/data 数据与算法，lib/ui 界面，test 测试，tool CLI）
docs/           截图
latest.json     版本清单，App 更新检测的国内备用源（jsDelivr CDN）
dist/           本机打包产物与安装说明（不入库，APK 走 Releases）
```

更多细节见 [`app/README.md`](app/README.md)。

**签名**：仓库不含任何 keystore。`app/android/key.properties` 已 gitignore；缺失时 release 构建自动回落到 debug 签名，可以直接编译运行。要发自己的正式版，按 Flutter 官方文档生成 keystore 并补上该文件。

## 发布新版本

1. 同步改三处版本号：`app/pubspec.yaml` 的 `version`、`app/lib/data/version.dart` 的 `kAppVersionFallback`（有测试强制一致）、根目录 `latest.json`。
2. `cd app && flutter build apk --release --split-per-abi`。
3. `gh release create v0.x.y --title ... --notes-file ... <三个 APK>`，APK 命名与 `latest.json` 里的 `apkUrl` 对齐。

## 声明

本项目只是记账工具，不构成任何投注建议。彩票每期独立随机，请量力而行。
