# 资源来源索引

更新日期 2026-12-14。运行时资源见 [JSON 清单](config/resources.json)，美术与界面规范见[资源与交互](../docs/04-资源与交互.md)。

| 目录 | 来源 | 维护方式 |
| --- | --- | --- |
| `models/characters/*.glb` | 本项目原创角色、野兽、竹、骨架与动画 | Blender 4.5.15 LTS 运行 `tools/export_game_models.py`，人物导出后调用 `tools/character_mesh.py` 生成最终网格 |
| `models/sources/characters.blend` | 可编辑的角色与生物源工程，不导入游戏 | `tools/export_game_models.py`，Godot通过同目录`.gdignore`跳过源文件 |
| `concepts/weapons/` | 非运行时武器造型与特效概念参考 | Godot通过`concepts/.gdignore`排除导入与发行 |
| `concepts/weapons/emerald_storm_sword_detail.png` | 翡翠直剑高清造型与环绕剑气特效概念图，1024×1536，透明底 | Codex ImageGen，2026-11-17；非运行时武器制作参考 |
| `audio/*.wav` | 本项目原创标准库波形合成，无第三方录音/采样 | `tools/generate_audio.py` |
| [cloud_sea.png](images/cloud_sea.png) | 云海女侠，1672×941 | 档案菜单、女侠头像 |
| [xuanbo_dusk.png](images/xuanbo_dusk.png) | 泫勃派剑客，1672×941 | 泫勃派预览、男侠头像 |
| [dusk_panorama.png](images/dusk_panorama.png) | 暮色群山，1774×887 | 模型预览、路线图、`shaders/dusk_sky.gdshader` 天空 |
| `images/training_yard_backdrop.webp`、`images/qianzhu_valley_menu.png` | 演武场与千竹岭早期场景参考，1672×941 | Codex ImageGen，2026-11-17 |
| `shaders/training_yard_ground.gdshader` | 青石铺地、草色和苔痕混合材质 | 3D 城区与演练场共用 |
| `concepts/weapons/emerald_storm_sword_concept.png` | 翡翠剑与剑气特效概念图，1024×1536，带透明通道 | Codex ImageGen，2026-11-17；仅作武器造型/材质/VFX参考，不参与运行时加载 |
| `fonts/NotoSansCJKsc-Regular.otf` | Adobe/Google Noto CJK | [字体来源与哈希](fonts/README.md)、[SIL OFL1.1](fonts/OFL.txt) |
| `models/probes/` | 本项目原创坐标/骨骼测试资产 | [探针说明](models/probes/README.md)，Godot导入和发行均排除 |
| `config/resources.json` | 正式运行时资源清单 | Godot启动严格校验路径、唯一ID与导入类型 |

## 暮色场景制作

2026-12-14 使用内置 ImageGen 参考用户提供的国风仙侠图生成三张原创图。下表记录生成提示词摘要。头像在 Godot 中用 `AtlasTexture` 取景，文字与按钮由界面绘制。

| 画面 | 提示词摘要 |
| --- | --- |
| 云海女侠 | 横幅仙侠 CG，黑发女侠居右，粉白花绣衣裙与金饰，掌上灵珠与金环。夕阳勾勒发丝，蓝灰群山、云海、远亭，左侧深色留白。无文字。 |
| 泫勃派剑客 | 延续女侠图的暮色与材质，居中束发男剑客，深蓝金绣交领长袍，身后有山门、灯笼、花枝与远瀑。两边留出操作空间。无文字。 |
| 暮色群山 | 2∶1 宽幅全景，夕阳、云海、层叠远山与楼阁，冷蓝阴影和暖金天光。无人物、无前景、无文字。 |

`characters.blend` 保存基础几何、骨骼和动画。使用 `python tools/character_mesh.py` 可从现有方尘和曹彬 GLB 重新生成男侠、女侠和曹彬的蒙皮网格。女侠 `blossom.glb` 复用方尘骨架、节点命名与动作，另有长裙、花饰和长发。职业专属外观、装备替换及 NPC 独立形象仍待制作。

小说来源和改编边界见[项目与故事](../docs/01-项目与故事.md)；玩法参考见[官网资料](../docs/11-官网参考资料.md)。原创资源不包含从《热血江湖》或其他商业游戏提取的模型、贴图、图标或音频。新增资源继续记录来源、许可、制作脚本和实际验证。
