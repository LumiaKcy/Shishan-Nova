# 狮山日日新

面向华中农业大学学生的 Android 校园客户端，用 Flutter 编写，界面采用 Material 3 Expressive。

> 这是独立的第三方应用，**不是学校官方应用**，与华中农业大学和狮山有你无隶属或授权关系。数据以学校官方系统为准。

当前版本：0.9.6

## 截图

<p align="center">
  <img src="docs/screenshots/today.png" width="24%" alt="今天">
  <img src="docs/screenshots/timetable.png" width="24%" alt="课表">
  <img src="docs/screenshots/exams.png" width="24%" alt="考试">
  <img src="docs/screenshots/bus.png" width="24%" alt="实时校巴">
</p>

平板布局：

<p align="center">
  <img src="docs/screenshots/tablet-today.png" width="32%" alt="平板：今天">
  <img src="docs/screenshots/tablet-timetable.png" width="32%" alt="平板：课表">
  <img src="docs/screenshots/tablet-exams.png" width="32%" alt="平板：考试双栏">
</p>

课表与考试为演示数据，地图 © OpenStreetMap contributors。

## 功能

- **课表**：从学校教务导入，离线查看；已同步的考试自动显示在对应周次；可手动添加课程、导出日历，并有桌面小部件
- **学业**：成绩与绩点、考试安排与倒计时、体育成绩和南湖跑记录
- **提醒**：课前和考前本地提醒，提前时间可自定义
- **校园**：空教室、图书馆检索与选座、我的借阅、实时校巴、充电桩、宿舍电量
- **资讯**：学校通知、校历、办事指南
- **外观**：深色模式、动态取色、平板布局、可选的液态玻璃底栏，支持系统的“减少动画”设置

不登录也能体验：首次打开选“演示模式”。

## 隐私

- 应用没有自己的服务器，查询直接发往学校系统。
- 学校密码只用于登录学校的统一身份认证，不保存到本机。
- 课表、成绩等数据保存在本机，可在“我的”里退出账号并清除。
- 部分学校系统只提供 HTTP，这些查询没有传输加密，请在可信网络下使用。涉及的域名见 `android/app/src/main/res/xml/network_security_config.xml`。

请只查询自己的账号，不要频繁自动刷新，并遵守学校的相关规定。

## 构建

需要 Flutter 3.47.9（stable）、JDK 17 和 Android SDK 36。最低支持 Android 9。

```bash
flutter pub get
flutter analyze
flutter test
scripts/build-apk.sh            # 只含 arm64
scripts/build-apk.sh universal  # 全部架构
```

安装包生成在 `build/app/outputs/flutter-apk/app-release.apk`。

### 签名

默认使用本机的调试签名，只适合自己测试。正式发布时新建 `android/key.properties`（已被 git 忽略）：

```properties
storeFile=/absolute/path/to/release.jks
storePassword=...
keyAlias=...
keyPassword=...
```

签名不同的安装包不能互相覆盖安装。

## 目录

| 路径 | 内容 |
|---|---|
| `lib/views/` | 页面与组件 |
| `lib/services/` | 学校系统的读取与本机存储 |
| `lib/models/`、`lib/controllers/` | 数据模型与状态 |
| `lib/theme/` | 主题与动效参数 |
| `shaders/` | 液态玻璃底栏的着色器 |
| `android/` | 小部件、提醒和原生读取部分 |
| `test/` | 自动化测试，数据均为虚构 |
| `scripts/` | 打包、图标与地图数据脚本 |

## 参与

欢迎提交 issue 和 pull request。提交前请运行 `flutter analyze` 和 `flutter test`。

**不要在 issue、截图或测试数据里附上真实的学号、姓名、成绩、Cookie 或密码。**

## 许可证

代码以 [Apache License 2.0](LICENSE) 发布。地图数据来自 © OpenStreetMap contributors，适用 ODbL 1.0；其他第三方内容见 [NOTICE](NOTICE)。
