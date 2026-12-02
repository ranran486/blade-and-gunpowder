# 公开源码、APK与可复现构建

## 两种资源环境

公开Git与源码ZIP只包含原创代码/公开许可资源、MIT文本和依赖署名。First Cut与派生帧不在Git历史中。源码首次导入使用MIT官方示例回退；此路径应能启动并运行代码级回归，但不是APK的完整原美术。

完整美术版需要构建者自行取得相应许可并将合法资源放在`assets/local_first_cut`。仓库不提供下载/提取原游戏的步骤，也不把维护者的授权声明当作对其他人的许可。完整像素命中、切割和动作回归必须在合法资源齐全时执行，不能把缺资源而未运行的测试计入通过。

## 源码验证

`tools/check_source.ps1`执行导入、公开资源无关回归和启动检查。指定Godot4.7.2可执行文件路径；报告在`builds/checks`。Python打包器只使用标准库，测试为`python tools/test_public_release.py`。源码自带清单`public-source-manifest.json`列出文件SHA256和字节数，`python tools/package_public_release.py --verify PATH`可检查源码文件夹或ZIP。

签名密钥、访问令牌、Git历史、开发缓存、个人工作记录和未明确许可的素材禁止进入源码包。公开源码是干净交付快照，不是维护者本地历史镜像。

## 六套服装与配置

公开快照设置`distribution/original_costumes_only=true`，只允许`current`和五个`orig_`主题。默认棕色+五主题共六套；旧`fc_*`衣装配置会回退默认，部件混搭隐藏，AI随机仅在这六套中选择。维护者本地默认模式继续兼容原测试配置。

公开应用标识为`org.bladeandgunpowder.public`，存档目录独立，不覆盖`org.bladeandgunpowder.game`。版本0.29.24/code66，Android-only/LAN43。

## Android导出

安装Godot4.7.2标准版及匹配Android模板，配置Android SDK（compile/target36）和JDK21。编辑器中验证Android导出配置后，运行`tools/build_android.ps1 -GodotPath PATH -JavaHome JDK_PATH`。默认输出`exports`，生成的调试密钥只在`.godot`中保留；不要提交它。更换签名无法覆盖维护者发布的安装包。

仅源码环境导出的APK使用回退美术；完整APK需要自行准备合法资源。提供的Release APK已做内容/CRC/签名/版本核验，具体执行结果见Release说明；未声称真机或商店审核通过。

维护者的`--licensed-apk-inputs`模式仅在本机构建输入中加入共享基底与五套主题适配，并移除原作20套目录和混搭源图。该目录不能作为源码发布，源码验证会拒绝这些额外资源。原First Cut/衍生文件不被项目MIT覆盖。
