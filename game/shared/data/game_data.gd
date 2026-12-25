extends Node
## エテルニア・ライフ・オンライン — 共通マスタデータ定義
## 全4カテゴリ16職業・スキルツリー・生活熟練度・武器3Dモデル定義をここで管理します

const DEFAULT_SERVER_PORT: int = 7777
const DEFAULT_BACKEND_URL: String = "http://127.0.0.1:3000"
const WORLD_LIMIT: float = 28.0

## カテゴリ一覧（転職画面のタブ表示用）
const JOB_CATEGORIES: Array = [
	{"id": "classic", "name": "⚔ 王道戦闘 (4)"},
	{"id": "tricky", "name": "🌀 トリッキー応用 (4)"},
	{"id": "eastern", "name": "🌸 和風・特殊 (4)"},
	{"id": "life", "name": "🔨 生産・生活 (4)"}
]

## 全16職業定義（自由ジョブチェンジ対応）
const JOBS: Dictionary = {
	# === 王道戦闘職 ===
	"warrior": {
		"category": "classic",
		"name": "剣士 (Warrior)",
		"role": "バランス近接アタッカー",
		"color": Color(0.84, 0.24, 0.24),
		"max_hp": 165,
		"move_speed": 6.2,
		"attack_power": 22,
		"attack_range": 2.7,
		"skill1_name": "旋風斬り",
		"skill1_power": 42,
		"skill1_radius": 3.8,
		"skill1_cooldown": 3.4,
		"ult_name": "ブレイドテンペスト",
		"ult_power": 92,
		"ult_radius": 5.2,
		"ult_heal": 0,
		"ult_color": Color(1.0, 0.35, 0.18),
		"default_weapon": "iron_sword"
	},
	"mage": {
		"category": "classic",
		"name": "魔法使い (Mage)",
		"role": "遠距離・元素範囲火力",
		"color": Color(0.24, 0.44, 0.92),
		"max_hp": 115,
		"move_speed": 5.8,
		"attack_power": 26,
		"attack_range": 6.6,
		"skill1_name": "メテオフレア",
		"skill1_power": 56,
		"skill1_radius": 4.2,
		"skill1_cooldown": 3.8,
		"ult_name": "スターフォール",
		"ult_power": 118,
		"ult_radius": 5.8,
		"ult_heal": 0,
		"ult_color": Color(0.35, 0.65, 1.0),
		"default_weapon": "oak_staff"
	},
	"archer": {
		"category": "classic",
		"name": "弓使い (Archer)",
		"role": "高機動・遠距離連射",
		"color": Color(0.20, 0.68, 0.38),
		"max_hp": 130,
		"move_speed": 7.0,
		"attack_power": 23,
		"attack_range": 7.2,
		"skill1_name": "アローレイン",
		"skill1_power": 46,
		"skill1_radius": 4.5,
		"skill1_cooldown": 3.2,
		"ult_name": "テンペストボレー",
		"ult_power": 98,
		"ult_radius": 6.0,
		"ult_heal": 0,
		"ult_color": Color(0.42, 0.95, 0.55),
		"default_weapon": "hunter_bow"
	},
	"priest": {
		"category": "classic",
		"name": "神官 (Priest)",
		"role": "パーティ回復・聖光支援",
		"color": Color(0.95, 0.90, 0.52),
		"max_hp": 140,
		"move_speed": 6.0,
		"attack_power": 17,
		"attack_range": 5.5,
		"skill1_name": "ホーリーライト",
		"skill1_power": 36,
		"skill1_radius": 4.0,
		"skill1_cooldown": 3.2,
		"ult_name": "聖域サンクチュアリ",
		"ult_power": 72,
		"ult_radius": 6.2,
		"ult_heal": 110,
		"ult_color": Color(1.0, 0.96, 0.50),
		"default_weapon": "holy_scepter"
	},

	# === トリッキー・応用職 ===
	"rogue": {
		"category": "tricky",
		"name": "盗賊 (Rogue)",
		"role": "超高速移動＆クリティカル",
		"color": Color(0.30, 0.28, 0.42),
		"max_hp": 125,
		"move_speed": 7.8,
		"attack_power": 25,
		"attack_range": 2.4,
		"skill1_name": "シャドウクロス",
		"skill1_power": 50,
		"skill1_radius": 3.4,
		"skill1_cooldown": 2.6,
		"ult_name": "ファントムダンス",
		"ult_power": 106,
		"ult_radius": 4.6,
		"ult_heal": 0,
		"ult_color": Color(0.68, 0.35, 0.98),
		"default_weapon": "twin_dagger"
	},
	"summoner": {
		"category": "tricky",
		"name": "召喚士 (Summoner)",
		"role": "精霊共闘・中距離魔法",
		"color": Color(0.22, 0.76, 0.78),
		"max_hp": 125,
		"move_speed": 6.1,
		"attack_power": 24,
		"attack_range": 6.2,
		"skill1_name": "精霊の雷撃",
		"skill1_power": 52,
		"skill1_radius": 4.4,
		"skill1_cooldown": 3.6,
		"ult_name": "古精霊アストラル召喚",
		"ult_power": 104,
		"ult_radius": 6.0,
		"ult_heal": 45,
		"ult_color": Color(0.28, 0.96, 0.92),
		"default_weapon": "spirit_grimoire"
	},
	"paladin": {
		"category": "tricky",
		"name": "重騎士 (Paladin)",
		"role": "最高HPの鉄壁タンク",
		"color": Color(0.74, 0.78, 0.88),
		"max_hp": 235,
		"move_speed": 5.5,
		"attack_power": 19,
		"attack_range": 2.6,
		"skill1_name": "大地割り",
		"skill1_power": 38,
		"skill1_radius": 4.0,
		"skill1_cooldown": 3.5,
		"ult_name": "イージスフォートレス",
		"ult_power": 78,
		"ult_radius": 5.4,
		"ult_heal": 85,
		"ult_color": Color(0.85, 0.92, 1.0),
		"default_weapon": "aegis_mace"
	},
	"alchemist": {
		"category": "tricky",
		"name": "錬金術師 (Alchemist)",
		"role": "爆裂薬と霊薬の万能型",
		"color": Color(0.62, 0.84, 0.25),
		"max_hp": 135,
		"move_speed": 6.3,
		"attack_power": 21,
		"attack_range": 5.4,
		"skill1_name": "爆裂フラスコ",
		"skill1_power": 48,
		"skill1_radius": 4.2,
		"skill1_cooldown": 3.3,
		"ult_name": "賢者のエリクサー",
		"ult_power": 88,
		"ult_radius": 5.5,
		"ult_heal": 75,
		"ult_color": Color(0.55, 1.0, 0.32),
		"default_weapon": "alchemy_flask"
	},

	# === 和風・特殊職 ===
	"samurai": {
		"category": "eastern",
		"name": "侍 (Samurai)",
		"role": "居合高火力・一閃の剣豪",
		"color": Color(0.88, 0.34, 0.52),
		"max_hp": 155,
		"move_speed": 6.6,
		"attack_power": 28,
		"attack_range": 3.0,
		"skill1_name": "居合・燕返し",
		"skill1_power": 58,
		"skill1_radius": 3.9,
		"skill1_cooldown": 3.4,
		"ult_name": "桜花一閃",
		"ult_power": 124,
		"ult_radius": 5.4,
		"ult_heal": 0,
		"ult_color": Color(1.0, 0.56, 0.78),
		"default_weapon": "sakura_katana"
	},
	"ninja": {
		"category": "eastern",
		"name": "忍者 (Ninja)",
		"role": "最速・手裏剣＆影分身",
		"color": Color(0.18, 0.22, 0.34),
		"max_hp": 130,
		"move_speed": 8.0,
		"attack_power": 24,
		"attack_range": 5.2,
		"skill1_name": "風魔手裏剣",
		"skill1_power": 48,
		"skill1_radius": 4.2,
		"skill1_cooldown": 2.7,
		"ult_name": "影分身・嵐舞",
		"ult_power": 108,
		"ult_radius": 5.2,
		"ult_heal": 0,
		"ult_color": Color(0.45, 0.58, 1.0),
		"default_weapon": "shinobi_blade"
	},
	"onmyoji": {
		"category": "eastern",
		"name": "陰陽師 (Onmyoji)",
		"role": "五芒星結界の広域制圧",
		"color": Color(0.56, 0.28, 0.85),
		"max_hp": 125,
		"move_speed": 6.0,
		"attack_power": 25,
		"attack_range": 6.2,
		"skill1_name": "破魔の霊符",
		"skill1_power": 52,
		"skill1_radius": 4.6,
		"skill1_cooldown": 3.5,
		"ult_name": "五芒星大結界",
		"ult_power": 112,
		"ult_radius": 6.4,
		"ult_heal": 40,
		"ult_color": Color(0.78, 0.42, 1.0),
		"default_weapon": "onmyo_fan"
	},
	"magitech": {
		"category": "eastern",
		"name": "魔導技師 (Magitech)",
		"role": "魔導銃＆衛星レーザー砲撃",
		"color": Color(0.92, 0.56, 0.16),
		"max_hp": 140,
		"move_speed": 6.3,
		"attack_power": 26,
		"attack_range": 7.0,
		"skill1_name": "パルスブラスト",
		"skill1_power": 54,
		"skill1_radius": 4.5,
		"skill1_cooldown": 3.5,
		"ult_name": "オービタルレーザー",
		"ult_power": 120,
		"ult_radius": 5.8,
		"ult_heal": 0,
		"ult_color": Color(0.25, 0.90, 1.0),
		"default_weapon": "magi_rifle"
	},

	# === 生産・生活職 ===
	"blacksmith": {
		"category": "life",
		"name": "鍛冶屋 (Blacksmith)",
		"role": "採掘＆武器クラフト達人",
		"color": Color(0.72, 0.36, 0.20),
		"max_hp": 175,
		"move_speed": 6.1,
		"attack_power": 21,
		"attack_range": 2.7,
		"skill1_name": "剛腕ハンマー",
		"skill1_power": 44,
		"skill1_radius": 3.6,
		"skill1_cooldown": 3.2,
		"ult_name": "匠の紅蓮一撃",
		"ult_power": 95,
		"ult_radius": 4.8,
		"ult_heal": 0,
		"ult_color": Color(1.0, 0.48, 0.15),
		"default_weapon": "smith_hammer"
	},
	"chef": {
		"category": "life",
		"name": "料理人 (Chef)",
		"role": "ごちそう大回復＆バフ支援",
		"color": Color(0.96, 0.94, 0.90),
		"max_hp": 150,
		"move_speed": 6.4,
		"attack_power": 18,
		"attack_range": 2.8,
		"skill1_name": "炎のフランベ",
		"skill1_power": 38,
		"skill1_radius": 3.8,
		"skill1_cooldown": 3.0,
		"ult_name": "極上フルコース",
		"ult_power": 55,
		"ult_radius": 6.0,
		"ult_heal": 125,
		"ult_color": Color(1.0, 0.72, 0.28),
		"default_weapon": "iron_pan"
	},
	"angler": {
		"category": "life",
		"name": "釣り師 (Angler)",
		"role": "大漁釣りボーナス＆水波技",
		"color": Color(0.18, 0.62, 0.86),
		"max_hp": 145,
		"move_speed": 6.6,
		"attack_power": 18,
		"attack_range": 4.5,
		"skill1_name": "大物一本釣り",
		"skill1_power": 40,
		"skill1_radius": 4.0,
		"skill1_cooldown": 3.0,
		"ult_name": "海神の潮流",
		"ult_power": 86,
		"ult_radius": 5.6,
		"ult_heal": 30,
		"ult_color": Color(0.22, 0.78, 1.0),
		"default_weapon": "fishing_rod"
	},
	"farmer": {
		"category": "life",
		"name": "農家 (Farmer)",
		"role": "伐採＆農業豊作ボーナス",
		"color": Color(0.45, 0.74, 0.24),
		"max_hp": 155,
		"move_speed": 6.7,
		"attack_power": 19,
		"attack_range": 3.0,
		"skill1_name": "大地耕し",
		"skill1_power": 40,
		"skill1_radius": 3.8,
		"skill1_cooldown": 3.0,
		"ult_name": "豊穣の恵み",
		"ult_power": 72,
		"ult_radius": 5.6,
		"ult_heal": 80,
		"ult_color": Color(0.42, 0.96, 0.35),
		"default_weapon": "farm_hoe"
	}
}

## スキルツリーノード表示定義
const SKILL_TREE_NODES: Array = [
	{
		"id": "atk_1",
		"tier": 1,
		"branch": "left",
		"title": "⚔ 武技・魔力の鍛錬",
		"desc": "全攻撃力 +15% / Rank",
		"max_rank": 3,
		"req_text": "条件なし"
	},
	{
		"id": "def_1",
		"tier": 1,
		"branch": "right",
		"title": "🛡 体術・健脚の心得",
		"desc": "最大HP +25 ＆ 移動速度 +8% / Rank",
		"max_rank": 3,
		"req_text": "条件なし"
	},
	{
		"id": "ult_unlock",
		"tier": 2,
		"branch": "center",
		"title": "🌟 職業固有・奥義解放 [3キー]",
		"desc": "現在の職業の最強奥義スキルを解放！（転職しても各職の奥義が発動！）",
		"max_rank": 1,
		"req_text": "要: 武技 or 体術 Rank 1"
	},
	{
		"id": "master_atk",
		"tier": 3,
		"branch": "left",
		"title": "🔥 極意・破壊の境地",
		"desc": "スキル1＆奥義の威力 +30% / Rank",
		"max_rank": 2,
		"req_text": "要: 武技 Rank 2"
	},
	{
		"id": "master_sup",
		"tier": 3,
		"branch": "right",
		"title": "🍃 極意・達人の呼吸",
		"desc": "全スキルCT -20% ＆ 回復量 +25% / Rank",
		"max_rank": 2,
		"req_text": "要: 体術 Rank 2"
	}
]

## 5大生活熟練度ラベル
const LIFE_SKILL_META: Dictionary = {
	"woodcutting": {"name": "🌲 伐採 (Woodcutting)", "bonus": "森の木から原木×2倍の豊作率UP"},
	"mining": {"name": "⛏ 採掘 (Mining)", "bonus": "鉱脈から銅鉱石×2倍の大鉱脈率UP"},
	"fishing": {"name": "🎣 釣り (Fishing)", "bonus": "釣り池から大漁×2倍＆ボーナスG率UP"},
	"crafting": {"name": "🔨 クラフト (Crafting)", "bonus": "装備・料理製作の熟練職人の証"},
	"farming": {"name": "🌱 農業 (Farming)", "bonus": "農園での収穫量＆成長ボーナス"}
}

## 武器・道具の3Dモデル＆攻撃力データ（全18種）
const WEAPONS: Dictionary = {
	"iron_sword": {"name": "鉄の片手剣", "type": "sword", "power": 15, "color": Color(0.80, 0.84, 0.90)},
	"flame_blade": {"name": "紅蓮の大剣", "type": "greatsword", "power": 34, "color": Color(1.0, 0.35, 0.12)},
	"oak_staff": {"name": "樫の魔導杖", "type": "staff", "power": 18, "color": Color(0.35, 0.78, 1.0)},
	"hunter_bow": {"name": "狩人の長弓", "type": "bow", "power": 17, "color": Color(0.65, 0.44, 0.24)},
	"holy_scepter": {"name": "星光の錫杖", "type": "scepter", "power": 14, "color": Color(1.0, 0.92, 0.42)},
	"twin_dagger": {"name": "影縫いの短剣", "type": "dagger", "power": 16, "color": Color(0.62, 0.45, 0.92)},
	"spirit_grimoire": {"name": "精霊の魔導書", "type": "grimoire", "power": 19, "color": Color(0.28, 0.95, 0.92)},
	"aegis_mace": {"name": "守護者の戦槌", "type": "hammer", "power": 16, "color": Color(0.82, 0.86, 0.95)},
	"alchemy_flask": {"name": "錬金フラスコ", "type": "flask", "power": 17, "color": Color(0.45, 1.0, 0.35)},
	"sakura_katana": {"name": "桜花の名刀", "type": "katana", "power": 24, "color": Color(1.0, 0.68, 0.84)},
	"shinobi_blade": {"name": "忍刀・疾風", "type": "katana", "power": 18, "color": Color(0.38, 0.46, 0.68)},
	"onmyo_fan": {"name": "五芒星の霊扇", "type": "fan", "power": 20, "color": Color(0.76, 0.42, 1.0)},
	"magi_rifle": {"name": "魔導パルスライフル", "type": "rifle", "power": 22, "color": Color(0.28, 0.88, 1.0)},
	"smith_hammer": {"name": "匠の鍛冶ハンマー", "type": "hammer", "power": 15, "color": Color(0.95, 0.50, 0.22)},
	"iron_pan": {"name": "特製鉄フライパン", "type": "pan", "power": 13, "color": Color(0.25, 0.25, 0.28)},
	"fishing_rod": {"name": "職人の釣竿", "type": "rod", "power": 10, "color": Color(0.72, 0.52, 0.28)},
	"farm_hoe": {"name": "開拓者のクワ", "type": "pickaxe", "power": 11, "color": Color(0.60, 0.66, 0.70)},
	"iron_pickaxe": {"name": "鉄のツルハシ", "type": "pickaxe", "power": 12, "color": Color(0.62, 0.66, 0.72)}
}

## フィールド採集・釣りスポット（生活熟練度カテゴリ付き）
const GATHER_SPOTS: Array = [
	{"id": "tree_1", "type": "tree", "life_cat": "woodcutting", "name": "若葉の木", "item_id": "wood_log", "item_name": "丈夫な原木", "pos": Vector3(-11.0, 0.0, -2.0)},
	{"id": "tree_2", "type": "tree", "life_cat": "woodcutting", "name": "大樹", "item_id": "wood_log", "item_name": "丈夫な原木", "pos": Vector3(-14.0, 0.0, 3.0)},
	{"id": "tree_3", "type": "tree", "life_cat": "woodcutting", "name": "森の木", "item_id": "wood_log", "item_name": "丈夫な原木", "pos": Vector3(-10.5, 0.0, 6.0)},
	{"id": "ore_1", "type": "ore", "life_cat": "mining", "name": "銅鉱脈", "item_id": "copper_ore", "item_name": "銅の鉱石", "pos": Vector3(11.5, 0.0, -1.5)},
	{"id": "ore_2", "type": "ore", "life_cat": "mining", "name": "輝く銅鉱脈", "item_id": "copper_ore", "item_name": "銅の鉱石", "pos": Vector3(14.0, 0.0, 3.5)},
	{"id": "pond_1", "type": "fish", "life_cat": "fishing", "name": "清流の釣り場", "item_id": "river_trout", "item_name": "虹色マス", "pos": Vector3(0.0, 0.0, 12.5)}
]

## モンスター湧き定義
const ENEMY_SPAWNS: Array = [
	{
		"spawn_id": "slime_1",
		"kind": "slime",
		"name": "グリーンスライム",
		"max_hp": 90,
		"attack": 10,
		"speed": 2.8,
		"exp": 50,
		"gold": 25,
		"drop_item": "slime_gel",
		"pos": Vector3(-6.0, 0.0, -11.0),
		"is_boss": false
	},
	{
		"spawn_id": "slime_2",
		"kind": "slime",
		"name": "グリーンスライム",
		"max_hp": 90,
		"attack": 10,
		"speed": 2.8,
		"exp": 50,
		"gold": 25,
		"drop_item": "slime_gel",
		"pos": Vector3(6.0, 0.0, -11.0),
		"is_boss": false
	},
	{
		"spawn_id": "slime_3",
		"kind": "slime",
		"name": "ブルースライム",
		"max_hp": 120,
		"attack": 13,
		"speed": 3.0,
		"exp": 65,
		"gold": 35,
		"drop_item": "slime_gel",
		"pos": Vector3(0.0, 0.0, -13.5),
		"is_boss": false
	},
	{
		"spawn_id": "mushroom_1",
		"kind": "mushroom",
		"name": "森のキノコモンスター",
		"max_hp": 145,
		"attack": 15,
		"speed": 3.1,
		"exp": 80,
		"gold": 45,
		"drop_item": "forest_mushroom",
		"pos": Vector3(-8.5, 0.0, -12.0),
		"is_boss": false
	},
	{
		"spawn_id": "mushroom_2",
		"kind": "mushroom",
		"name": "森のキノコモンスター",
		"max_hp": 145,
		"attack": 15,
		"speed": 3.1,
		"exp": 80,
		"gold": 45,
		"drop_item": "forest_mushroom",
		"pos": Vector3(8.5, 0.0, -13.0),
		"is_boss": false
	},
	{
		"spawn_id": "boss_golem",
		"kind": "golem",
		"name": "【RAID BOSS】古代守護ゴーレム",
		"max_hp": 600,
		"attack": 24,
		"speed": 2.2,
		"exp": 280,
		"gold": 200,
		"drop_item": "golem_core",
		"pos": Vector3(0.0, 0.0, -22.0),
		"is_boss": true
	}
]
