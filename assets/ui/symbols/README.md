# 本地测试符号资源

19 个原创 SVG 与沿用 GearButton 32点齿形的精修 gear.svg，从 docs/art/ui-symbols-2026-11-14/refined 原稿接入。透明背景、钢色与旧铜，未导入市场游戏美术。市场作品只作设计方法参考，研究链接与草稿 manifest 保存在上述设计目录。

人物头像使用已有 First Cut body_spr_pstand 经现有 dust_palette 材质渲染的36×48 PNG（assets/local_first_cut/ui_avatar.png，按工程约定忽略Git）；头/上衣/裤装图标用此图的 AtlasTexture 区域。刀身为已有 blade_spr_pmid，枪为 FirearmIcon 原图区域，立弹沿用原绘制。头像只限本地测试，权利边界与原 First Cut 资源相同；发行前需解决授权。没有本地测试素材时使用原创符号回退。

Godot 导入配置和 UID 随生产资源保留；docs/.gdignore 排除设计草稿，导出只核验本目录20图及本地头像纹理。
