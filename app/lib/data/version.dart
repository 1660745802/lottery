/// 兜底版本号：正常情况下由 package_info_plus 从安装包里读，
/// 读不到（单元测试、桌面调试）时用它。改动 pubspec 版本时同步改这里，
/// test/version_test.dart 会强制两者一致。
const kAppVersionFallback = '0.4.0';
