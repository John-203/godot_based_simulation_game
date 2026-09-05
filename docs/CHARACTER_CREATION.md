# 角色创建与运行时随机生成

正式入口为 `res://scenes/character_creation.tscn`。该场景负责姓名、性格三维、基础能力与外观，不包含素材导入、删除、适配参数编辑或调试网格，也不会改写角色配件工作台的数据。

## 数据流

```text
工作台维护 catalog.json / fit_profiles.json
→ CharacterAppearanceCatalog 只读解析
→ CharacterGenerator 或 CharacterCreationScreen 产出 CharacterProfile
→ CharacterPortrait 显示 AppearanceSpec
```

`CharacterProfile` 与 `CharacterAppearanceSpec` 都是可序列化 `Resource`。存档应调用 `to_dictionary()` 保存最终姓名、性格三维、基础能力、体型、部件 ID、颜色和变换覆盖，不应只保存随机种子。

`CharacterAppearanceSpec` 版本 2 增加 `extra_layers`，版本 3 为其补充可选镜像配对参数。这是一个可重复、无语义分类的实例数组；同一 `asset_id` 可以添加多次，每个实例分别保存稳定 `instance_id`、显示开关、颜色、绝对 `position / scale / rotation` 与绝对 `draw_order`。镜像实例另外保存 `pair_mode`、`source_side`、`pair_anchor` 和 `pair_spacing`。版本 1 外观读取时迁移为空数组；版本 2 已有实例默认迁移为单件，不会凭空改变旧角色外观。

创建界面用便于阅读的百分比显示连续值，数据层仍保持归一化浮点数：

- 外向性、利他性、理性：`-1.0` 到 `1.0`，界面显示为 `-100%` 到 `100%`；
- 力量、智力、社交：`0.0` 到 `1.0`，界面显示为 `0%` 到 `100%`；
- 内置随机生成时，基础能力暂用 `0.25` 到 `0.90`，避免未经平衡就生成完全失能或满值角色。

眼睛在生产角色中分为两类选择：眼白与眼眶通过共同 `set_id` 组成一个“眼型”，创建界面和随机生成会成组选择；瞳孔拥有独立选择器，也由随机生成器独立抽取。三层使用各自的体型适配参数，因此兼容关系不会导致位置、缩放、旋转或双眼间距联动。

创建界面会列出工作台已经导入的通用素材。添加时可以选择“镜像成对”，以源图作为画面左侧实例并按眼睛、眉毛相同的 `mirror_x` 方式生成另一侧；添加后仍可逐实例开启或关闭镜像，并调整双件中心间距。玩家也可以添加、复制、删除实例，编辑绝对变换与绘制序号，并用“上移一层 / 下移一层”跨越固定身体部件；界面同时显示当前实例紧邻的上一层和下一层。素材本身仍只由工作台维护，创建界面不会写目录或删除 PNG。内置随机生成暂时不添加通用实例，未来可在素材和体型校准充足后通过独立策略扩展。

## 当前男性立绘临时规则

男性五官素材尚未完成时，生产立绘会根据 `male_` 体型默认隐藏眉毛、眼睛三层、鼻子与嘴巴。男性随机生成的前发固定为目录第一项 `spiky_short`，并隐藏没有配套关系的后发层，避免与随机长发叠加。部件 ID 仍完整保存在角色档案中，未来完成男性素材校准后无需迁移现有存档即可恢复显示。

## 游戏过程中生成新角色

```gdscript
const CharacterGeneratorScript = preload("res://game/characters/character_generator.gd")

var profile := CharacterGeneratorScript.random_profile(world_seed + arrival_index)
```

当前避难所领域也提供一步式桥接：

```gdscript
var resident := CharacterGeneratorScript.random_character(
    world_seed + arrival_index,
    "arrival_%d" % arrival_index,
)
state.add_character(resident)
```

该方法一次性随机姓名、外观、性格三维和基础能力，并完整映射到 `ShelterCharacter`。饱食、压力、身心健康容器、关系和记忆仍由进入具体游戏状态时初始化；新角色默认心理稳定且没有营养负面状态、伤情或疾病，因此派生显示为“安康”，而不是获得一个随机健康百分比。

也可以长期持有实例：

```gdscript
var character_generator := CharacterGenerator.new()
var profile := character_generator.generate_random_profile(appearance_seed, requested_id)
```

每次调用都创建独立的 `RandomNumberGenerator`，不会消耗避难所模拟或对话判定所用的随机序列。外观、身份和属性还使用相互独立的派生随机流，传入相同非零种子会稳定得到同一个完整角色；角色存档仍应保存最终结果，以防未来素材目录扩充后组合顺序变化。

## 创建场景接口

场景在确认时发出：

```gdscript
signal character_created(profile: CharacterProfile)
signal creation_cancelled
```

可由上层菜单调用：

```gdscript
creation_screen.randomize_character(optional_seed)
creation_screen.set_draft_profile(existing_profile)
var snapshot := creation_screen.current_profile()
```

`current_profile()` 返回脱离 UI 草稿的深拷贝，其中已经包含性格三维与基础能力。外部在收到 `character_created` 后只需初始化动态状态、关系与记忆，再加入具体游戏状态。

## 标题流程与主角交接

正式新游戏流程固定为：

```text
标题画面“开始游戏”
→ GameApp 打开角色创建
→ 玩家确认并发出 character_created(profile)
→ GameApp 复制最终档案
→ 在游戏节点进入场景树前调用 configure_new_game(profile)
→ 自定义角色替换新局中的主角身份、外观、性格和能力
→ 进入对话 Demo 的玩家行动界面
```

取消创建只返回标题，不保留半完成草稿。存档保存的是进入游戏后的最终主角档案和完整运行状态；从标题读取时不再经过角色创建。标题导航、读取流程和存档边界见 [应用入口与存档系统](APP_FLOW_AND_SAVE_SYSTEM.md)。

## 预留的部件变形接口

`AppearanceSpec.transform_overrides` 已固定为按槽位保存以下可选字段：

```text
position
scale
rotation
pair_spacing
```

运行时目录解析器已经能够应用这些字段，但当前内置随机生成器始终留下空字典，避免对尚未校准的体型和部件产生错误变形。

未来完成校准后，可以注入单独的变形策略并显式开启：

```gdscript
generator.set_transform_randomizer(my_transform_strategy)
var profile := generator.generate_random_profile(seed, "", {
    "randomize_transforms": true,
})
```

策略签名为 `Callable(spec, rng, options) -> Dictionary`。这一扩展不会要求改动角色存档格式、创建场景或立绘呈现组件。
