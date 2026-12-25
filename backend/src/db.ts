import { DatabaseSync } from 'node:sqlite';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

const dataDir = path.resolve(__dirname, '..', 'data');
if (!fs.existsSync(dataDir)) {
  fs.mkdirSync(dataDir, { recursive: true });
}

export const DB_PATH = path.join(dataDir, 'mmorpg.sqlite');
export const db = new DatabaseSync(DB_PATH);

db.exec('PRAGMA journal_mode = WAL;');
db.exec('PRAGMA foreign_keys = ON;');

export const LIFE_SKILL_CATEGORIES = ['woodcutting', 'mining', 'fishing', 'crafting', 'farming'] as const;

export function initDatabase(): void {
  db.exec(`
    CREATE TABLE IF NOT EXISTS accounts (
      id TEXT PRIMARY KEY,
      username TEXT UNIQUE NOT NULL,
      created_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS characters (
      id TEXT PRIMARY KEY,
      account_id TEXT NOT NULL,
      name TEXT UNIQUE NOT NULL,
      current_job TEXT NOT NULL DEFAULT 'warrior',
      level INTEGER NOT NULL DEFAULT 1,
      exp INTEGER NOT NULL DEFAULT 0,
      gold INTEGER NOT NULL DEFAULT 500,
      skill_points INTEGER NOT NULL DEFAULT 2,
      learned_skills_json TEXT NOT NULL DEFAULT '{}',
      zone_id TEXT NOT NULL DEFAULT 'starter_town',
      pos_x REAL NOT NULL DEFAULT 0.0,
      pos_z REAL NOT NULL DEFAULT 4.0,
      updated_at TEXT NOT NULL,
      FOREIGN KEY (account_id) REFERENCES accounts(id)
    );

    CREATE TABLE IF NOT EXISTS character_skills (
      character_id TEXT NOT NULL,
      skill_category TEXT NOT NULL,
      level INTEGER NOT NULL DEFAULT 1,
      exp INTEGER NOT NULL DEFAULT 0,
      PRIMARY KEY (character_id, skill_category),
      FOREIGN KEY (character_id) REFERENCES characters(id)
    );

    CREATE TABLE IF NOT EXISTS items_master (
      item_id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      category TEXT NOT NULL,
      equip_slot TEXT NOT NULL DEFAULT '',
      max_stack INTEGER NOT NULL DEFAULT 99,
      base_power INTEGER NOT NULL DEFAULT 0,
      sell_price INTEGER NOT NULL DEFAULT 10,
      description TEXT NOT NULL DEFAULT ''
    );

    CREATE TABLE IF NOT EXISTS inventories (
      id TEXT PRIMARY KEY,
      character_id TEXT NOT NULL,
      item_id TEXT NOT NULL,
      quantity INTEGER NOT NULL DEFAULT 1,
      is_equipped INTEGER NOT NULL DEFAULT 0,
      equip_slot TEXT NOT NULL DEFAULT '',
      options_json TEXT NOT NULL DEFAULT '{}',
      FOREIGN KEY (character_id) REFERENCES characters(id),
      FOREIGN KEY (item_id) REFERENCES items_master(item_id)
    );

    CREATE TABLE IF NOT EXISTS market_listings (
      id TEXT PRIMARY KEY,
      seller_id TEXT NOT NULL,
      seller_name TEXT NOT NULL,
      item_id TEXT NOT NULL,
      quantity INTEGER NOT NULL,
      price_per_unit INTEGER NOT NULL,
      options_json TEXT NOT NULL DEFAULT '{}',
      listed_at TEXT NOT NULL,
      FOREIGN KEY (seller_id) REFERENCES characters(id),
      FOREIGN KEY (item_id) REFERENCES items_master(item_id)
    );

    CREATE TABLE IF NOT EXISTS guilds (
      id TEXT PRIMARY KEY,
      name TEXT UNIQUE NOT NULL,
      leader_id TEXT NOT NULL,
      created_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS guild_members (
      guild_id TEXT NOT NULL,
      character_id TEXT NOT NULL,
      role TEXT NOT NULL DEFAULT 'member',
      PRIMARY KEY (guild_id, character_id)
    );

    CREATE TABLE IF NOT EXISTS housing_plots (
      id TEXT PRIMARY KEY,
      owner_id TEXT UNIQUE NOT NULL,
      room_level INTEGER NOT NULL DEFAULT 1,
      FOREIGN KEY (owner_id) REFERENCES characters(id)
    );

    CREATE TABLE IF NOT EXISTS housing_furnitures (
      id TEXT PRIMARY KEY,
      plot_id TEXT NOT NULL,
      furniture_item_id TEXT NOT NULL,
      grid_x INTEGER NOT NULL,
      grid_z INTEGER NOT NULL,
      rotation INTEGER NOT NULL DEFAULT 0,
      FOREIGN KEY (plot_id) REFERENCES housing_plots(id)
    );

    CREATE TABLE IF NOT EXISTS farm_crops (
      id TEXT PRIMARY KEY,
      plot_id TEXT NOT NULL,
      tile_index INTEGER NOT NULL,
      seed_item_id TEXT NOT NULL,
      planted_at TEXT NOT NULL,
      watered_at TEXT NOT NULL
    );
  `);

  migrateCharactersColumns();
  seedMasterItems();
}

// 既存DBファイルがある場合も安全に新カラムを追加
function migrateCharactersColumns(): void {
  const cols = db.prepare('PRAGMA table_info(characters)').all() as Array<{ name: string }>;
  const colNames = new Set(cols.map((c) => c.name));
  if (!colNames.has('skill_points')) {
    db.exec('ALTER TABLE characters ADD COLUMN skill_points INTEGER NOT NULL DEFAULT 2;');
  }
  if (!colNames.has('learned_skills_json')) {
    db.exec("ALTER TABLE characters ADD COLUMN learned_skills_json TEXT NOT NULL DEFAULT '{}';");
  }
}

export function ensureLifeSkills(characterId: string): void {
  const stmt = db.prepare(`
    INSERT OR IGNORE INTO character_skills (character_id, skill_category, level, exp)
    VALUES (?, ?, 1, 0)
  `);
  for (const cat of LIFE_SKILL_CATEGORIES) {
    stmt.run(characterId, cat);
  }
}

function seedMasterItems(): void {
  const items = [
    // 王道戦闘・和風・特殊・生活 武器＆道具
    ['iron_sword', '鉄の片手剣', 'weapon', 'right_hand', 1, 15, 120, '剣士の基本武器。攻撃力+15'],
    ['flame_blade', '紅蓮の大剣', 'weapon', 'right_hand', 1, 34, 480, 'クラフトで作れる強力な炎の大剣。攻撃力+34'],
    ['oak_staff', '樫の魔導杖', 'weapon', 'right_hand', 1, 18, 130, '魔法使いの基本杖。魔力+18'],
    ['hunter_bow', '狩人の長弓', 'weapon', 'right_hand', 1, 17, 130, '弓使いの軽量な弓。攻撃力+17'],
    ['holy_scepter', '星光の錫杖', 'weapon', 'right_hand', 1, 14, 140, '神官の癒しの錫杖。治癒＆魔力+14'],
    ['twin_dagger', '影縫いの短剣', 'weapon', 'right_hand', 1, 16, 135, '盗賊の素早い短剣。攻撃力+16'],
    ['spirit_grimoire', '精霊の魔導書', 'weapon', 'right_hand', 1, 19, 150, '召喚士の精霊契約書。魔力+19'],
    ['aegis_mace', '守護者の戦槌', 'weapon', 'right_hand', 1, 16, 150, '重騎士の重厚な戦槌。攻撃力+16'],
    ['alchemy_flask', '錬金術師のフラスコ', 'weapon', 'right_hand', 1, 17, 140, '爆薬と霊薬を操るフラスコ。攻撃力+17'],
    ['sakura_katana', '桜花の名刀', 'weapon', 'right_hand', 1, 24, 220, '東方の桜島で打たれた鋭い日本刀。攻撃力+24'],
    ['shinobi_blade', '忍刀・疾風', 'weapon', 'right_hand', 1, 18, 160, '忍者の軽快な忍刀。攻撃力+18'],
    ['onmyo_fan', '五芒星の霊扇', 'weapon', 'right_hand', 1, 20, 180, '陰陽師が結界を張る霊扇。魔力+20'],
    ['magi_rifle', '魔導パルスライフル', 'weapon', 'right_hand', 1, 22, 200, '魔導技師の光学魔導銃。攻撃力+22'],
    ['smith_hammer', '匠の鍛冶ハンマー', 'tool', 'right_hand', 1, 15, 110, '鍛冶屋の魂が宿るハンマー'],
    ['iron_pan', '特製鉄フライパン', 'tool', 'right_hand', 1, 13, 100, '料理人のごちそうを生み出す鉄鍋'],
    ['fishing_rod', '職人の釣竿', 'tool', 'right_hand', 1, 10, 90, '水辺で魚を釣るための竿'],
    ['farm_hoe', '開拓者のクワ', 'tool', 'right_hand', 1, 11, 90, '畑を耕す頑丈なクワ'],
    ['iron_pickaxe', '鉄のツルハシ', 'tool', 'right_hand', 1, 12, 95, '鉱石の採掘効率が上がる道具'],
    // 素材・消費・家具
    ['wood_log', '丈夫な原木', 'material', '', 99, 0, 15, '木を伐採して得られる木材素材'],
    ['copper_ore', '銅の鉱石', 'material', '', 99, 0, 25, '岩場から採掘できる金属素材'],
    ['river_trout', '虹色マス', 'material', '', 99, 0, 35, '池で釣れる新鮮な川魚。料理素材'],
    ['slime_gel', 'スライムゼリー', 'material', '', 99, 0, 20, 'スライムが落とすぷるぷるした素材'],
    ['forest_mushroom', '森の赤キノコ', 'material', '', 99, 0, 30, '森のキノコモンスターが落とす香り高いキノコ'],
    ['golem_core', '古代ゴーレム核', 'material', '', 99, 0, 220, 'レイドボスが落とす希少な魔力核'],
    ['heal_potion', '特製回復ポーション', 'consumable', '', 99, 60, 50, 'HPを60回復する冒険の必需品'],
    ['grilled_fish', '虹色マスの塩焼き', 'consumable', '', 99, 90, 90, '釣り魚から作る料理。HP回復＆活力アップ'],
    ['mushroom_stew', '濃厚キノコシチュー', 'consumable', '', 99, 120, 120, '森の赤キノコを煮込んだ絶品シチュー'],
    ['wooden_table', 'カントリーテーブル', 'furniture', '', 10, 0, 150, 'マイルームに配置できる木製家具']
  ];

  const stmt = db.prepare(`
    INSERT OR REPLACE INTO items_master
      (item_id, name, category, equip_slot, max_stack, base_power, sell_price, description)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?)
  `);

  db.exec('BEGIN');
  try {
    for (const item of items) {
      stmt.run(...item);
    }
    db.exec('COMMIT');
  } catch (err) {
    db.exec('ROLLBACK');
    throw err;
  }
}

export function withTransaction<T>(fn: () => T): T {
  db.exec('BEGIN IMMEDIATE');
  try {
    const result = fn();
    db.exec('COMMIT');
    return result;
  } catch (err) {
    db.exec('ROLLBACK');
    throw err;
  }
}

export function newId(): string {
  return crypto.randomUUID();
}
