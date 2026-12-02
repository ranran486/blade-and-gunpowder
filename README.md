# 刃与硝烟 · Blade and Gunpowder

Godot 4.7.2 制作的横屏刀枪对战原型，当前仅维护 Android，桌面用于开发和验证。原创代码按 [MIT](LICENSE) 开源；游戏素材的许可边界见 [素材说明](third_party/ASSET_LICENSES.md)。

**当前公开版本：0.29.24，Android code66，局域网协议43。**

- [下载 Android APK 与源码压缩包](https://github.com/ranran486/blade-and-gunpowder/releases)
- [构建、测试与资源准备](docs/public-build.md)
- [第三方署名](THIRD_PARTY_NOTICES.md)

## 游戏内容

训练、四档电脑对战和同一Wi-Fi局域网双人对战，共用刀剑、射击、装填、闪避、后撤与回合规则。全屏符号界面支持触控、键盘和手柄，长按图标查看说明；设置会保存在本机。

公开版只提供六套服饰选项：**默认棕色、赛博机能、西部、浪人、废土、哥特**。不包含原作二十套混搭菜单，也不启用归档牛仔人物重构。服饰造型/配色属于本项目设计，实际适配动作使用的第三方基底不因此成为MIT素材。

## 从源码运行

1. 安装 Godot **4.7.2 标准版**，渲染器使用 Compatibility。
2. 克隆仓库后，在Godot中导入 `project.godot`，等待导入完成。
3. 运行主场景。开始菜单可进入训练、电脑、局域网或设置。

公开源码不包含First Cut原图、原音效或派生服装动作帧；没有合法本地素材时会使用已获MIT许可的官方示例机器人与内置几何回退。该回退可运行，但视觉、服装效果及像素轮廓不同于发布APK。请勿把源码截图或回退运行当作完整美术版验证。

## 操作

- 触屏：左侧滑动走位/闪避，后方双击后撤；右侧选刀并松手出刀；枪键射击，空弹时点击换弹。齿轮进入菜单。
- 键盘：A/D移动，W/E/S选择刀位，J按住选择并松手出刀，L射击，R换弹，Esc菜单。
- 手柄：方向键走位，A斩击，B射击，Y换弹，Start菜单；菜单内A确认、B返回。

## 测试与构建

公开源码可以直接运行资源无关的回归（PowerShell）：

```powershell
./tools/check_source.ps1 -GodotPath "C:/Tools/Godot/godot.exe"
python tools/test_public_release.py
```

Android要求ARM64、Android 7.0/API24起；本次构建targetSdk36。配置Godot Android导出模板、Android SDK与JDK21后：

```powershell
$env:JAVA_HOME = "C:/Tools/jdk-21"
./tools/build_android.ps1 -GodotPath "C:/Tools/Godot/godot.exe"
```

使用自己的调试签名构建的APK不能覆盖维护者的已签名APK；请使用独立包名或先自行备份并卸载对应公开测试应用。仓库没有任何签名私钥。公开版应用标识与本地旧测试版分开，避免覆盖旧版存档。

## 许可与发布范围

本项目原创代码、文档、UI符号和程序合成音效适用MIT；Godot官方示例、触控代码改编与GUT保留各自MIT声明。First Cut作者Drasnus保留其基底素材及派生帧的权利，它们不随源码Git/源码ZIP公开，也不适用项目MIT。

发布者确认拥有本项目APK的公开分发授权，因此Release中单独提供含相应基底的APK；这不向他人转授素材提取、独立再分发、修改或商业使用权限。详见 [ASSET_LICENSES](third_party/ASSET_LICENSES.md)。不自动下载或提取第三方游戏。

项目仍为原型；桌面自动化和GPU画面核对不能代替Android手机手感、持续性能和双手机验收。仅提供局域网连接，不提供公网匹配服务。iOS开发已取消。
