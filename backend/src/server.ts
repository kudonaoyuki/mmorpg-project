import http from 'node:http';
import { db, DB_PATH, ensureLifeSkills, initDatabase, LIFE_SKILL_CATEGORIES, newId, withTransaction } from './db.ts';

const PORT = Number(process.env.PORT ?? 3000);

// クラフトレシピ定義（データ駆動）
interface CraftRecipe {
  recipe_id: string;
  result_item_id: string;
  result_qty: number;
  ingredients: Array<{ item_id: string; qty: number }>;
}

const RECIPES: CraftRecipe[] = [
  {
    recipe_id: 'craft_flame_blade',
    result_item_id: 'flame_blade',
    result_qty: 1,
    ingredients: [
      { item_id: 'wood_log', qty: 2 },
      { item_id: 'copper_ore', qty: 3 }
    ]
  },
  {
    recipe_id: 'craft_sakura_katana',
    result_item_id: 'sakura_katana',
    result_qty: 1,
    ingredients: [
      { item_id: 'copper_ore', qty: 2 },
      { item_id: 'slime_gel', qty: 1 }
    ]
  },
  {
    recipe_id: 'craft_heal_potion',
    result_item_id: 'heal_potion',
    result_qty: 2,
    ingredients: [
      { item_id: 'slime_gel', qty: 2 }
    ]
  },
  {
    recipe_id: 'craft_grilled_fish',
    result_item_id: 'grilled_fish',
    result_qty: 1,
    ingredients: [
      { item_id: 'river_trout', qty: 1 },
      { item_id: 'wood_log', qty: 1 }
    ]
  },
  {
    recipe_id: 'craft_mushroom_stew',
    result_item_id: 'mushroom_stew',
    result_qty: 1,
    ingredients: [
      { item_id: 'forest_mushroom', qty: 2 }
    ]
  },
  {
    recipe_id: 'craft_wooden_table',
    result_item_id: 'wooden_table',
    result_qty: 1,
    ingredients: [
      { item_id: 'wood_log', qty: 4 }
    ]
  }
];

// ハイブリッド・スキルツリーノード定義（サーバー権威検証用）
interface SkillNodeDef {
  id: string;
  max_rank: number;
  cost: number;
  requires_any?: Array<{ node_id: string; min_rank: number }>;
}

const SKILL_NODES: Record<string, SkillNodeDef> = {
  atk_1: { id: 'atk_1', max_rank: 3, cost: 1 },
  def_1: { id: 'def_1', max_rank: 3, cost: 1 },
  ult_unlock: {
    id: 'ult_unlock',
    max_rank: 1,
    cost: 1,
    requires_any: [
      { node_id: 'atk_1', min_rank: 1 },
      { node_id: 'def_1', min_rank: 1 }
    ]
  },
  master_atk: {
    id: 'master_atk',
    max_rank: 2,
    cost: 1,
    requires_any: [{ node_id: 'atk_1', min_rank: 2 }]
  },
  master_sup: {
    id: 'master_sup',
    max_rank: 2,
    cost: 1,
    requires_any: [{ node_id: 'def_1', min_rank: 2 }]
  }
};

// 各職業の初期武器（game/shared/data/game_data.gd の JOBS[].default_weapon と揃える）
const STARTER_WEAPONS: Record<string, string> = {
  warrior: 'iron_sword',
  mage: 'oak_staff',
  archer: 'hunter_bow',
  priest: 'holy_scepter',
  rogue: 'twin_dagger',
  summoner: 'spirit_grimoire',
  paladin: 'aegis_mace',
  alchemist: 'alchemy_flask',
  samurai: 'sakura_katana',
  ninja: 'shinobi_blade',
  onmyoji: 'onmyo_fan',
  magitech: 'magi_rifle',
  blacksmith: 'smith_hammer',
  chef: 'iron_pan',
  angler: 'fishing_rod',
  farmer: 'farm_hoe'
};

function sendJson(res: http.ServerResponse, status: number, payload: unknown): void {
  const body = JSON.stringify(payload);
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type'
  });
  res.end(body);
}

async function readJsonBody(req: http.IncomingMessage): Promise<Record<string, unknown>> {
  const chunks: Buffer[] = [];
  for await (const chunk of req) {
    chunks.push(Buffer.isBuffer(chunk) ? chunk : Buffer.from(chunk));
  }
  const raw = Buffer.concat(chunks).toString('utf-8').trim();
  if (!raw) return {};
  return JSON.parse(raw) as Record<string, unknown>;
}

function parseLearnedSkills(raw: string): Record<string, number> {
  try {
    const parsed = JSON.parse(raw || '{}');
    if (parsed && typeof parsed === 'object') {
      return parsed as Record<string, number>;
    }
  } catch {
    // ignore
  }
  return {};
}

function addItemToInventory(characterId: string, itemId: string, quantity: number): void {
  const master = db.prepare('SELECT item_id, max_stack, equip_slot FROM items_master WHERE item_id = ?').get(itemId) as
    | { item_id: string; max_stack: number; equip_slot: string }
    | undefined;
  if (!master) {
    throw new Error(`Unknown item_id: ${itemId}`);
  }

  if (master.max_stack > 1) {
    const existing = db.prepare(
      'SELECT id, quantity FROM inventories WHERE character_id = ? AND item_id = ? AND is_equipped = 0 LIMIT 1'
    ).get(characterId, itemId) as { id: string; quantity: number } | undefined;

    if (existing) {
      db.prepare('UPDATE inventories SET quantity = quantity + ? WHERE id = ?').run(quantity, existing.id);
      return;
    }
  }

  db.prepare(`
    INSERT INTO inventories (id, character_id, item_id, quantity, is_equipped, equip_slot, options_json)
    VALUES (?, ?, ?, ?, 0, ?, '{}')
  `).run(newId(), characterId, itemId, quantity, master.equip_slot);
}

function consumeItemFromInventory(characterId: string, itemId: string, quantity: number): void {
  const row = db.prepare(
    'SELECT id, quantity FROM inventories WHERE character_id = ? AND item_id = ? AND is_equipped = 0 LIMIT 1'
  ).get(characterId, itemId) as { id: string; quantity: number } | undefined;

  if (!row || row.quantity < quantity) {
    throw new Error(`素材が不足しています (${itemId})`);
  }

  if (row.quantity === quantity) {
    db.prepare('DELETE FROM inventories WHERE id = ?').run(row.id);
  } else {
    db.prepare('UPDATE inventories SET quantity = quantity - ? WHERE id = ?').run(quantity, row.id);
  }
}

function addLifeSkillExp(characterId: string, category: string, expGain: number): { level: number; exp: number; leveled_up: boolean } {
  ensureLifeSkills(characterId);
  const row = db.prepare(
    'SELECT level, exp FROM character_skills WHERE character_id = ? AND skill_category = ?'
  ).get(characterId, category) as { level: number; exp: number } | undefined;

  let level = row ? row.level : 1;
  let exp = (row ? row.exp : 0) + expGain;
  let leveledUp = false;

  while (exp >= level * 60) {
    exp -= level * 60;
    level += 1;
    leveledUp = true;
  }

  db.prepare(
    'UPDATE character_skills SET level = ?, exp = ? WHERE character_id = ? AND skill_category = ?'
  ).run(level, exp, characterId, category);

  return { level, exp, leveled_up: leveledUp };
}

function getCharacterPayload(characterId: string): Record<string, unknown> {
  const character = db.prepare('SELECT * FROM characters WHERE id = ?').get(characterId) as Record<string, unknown> | undefined;
  if (!character) {
    throw new Error('Character not found');
  }
  ensureLifeSkills(characterId);

  const inventory = db.prepare(`
    SELECT i.id, i.item_id, i.quantity, i.is_equipped, i.equip_slot, m.name, m.category, m.base_power, m.description
    FROM inventories i
    JOIN items_master m ON m.item_id = i.item_id
    WHERE i.character_id = ?
    ORDER BY i.is_equipped DESC, m.category ASC, m.name ASC
  `).all(characterId);

  const lifeRows = db.prepare(`
    SELECT skill_category, level, exp FROM character_skills WHERE character_id = ?
  `).all(characterId) as Array<{ skill_category: string; level: number; exp: number }>;

  const lifeSkills: Record<string, { level: number; exp: number; next_exp: number }> = {};
  for (const r of lifeRows) {
    lifeSkills[r.skill_category] = { level: r.level, exp: r.exp, next_exp: r.level * 60 };
  }

  const learnedSkills = parseLearnedSkills(String(character.learned_skills_json ?? '{}'));

  return {
    character: {
      ...character,
      learned_skills: learnedSkills
    },
    inventory,
    life_skills: lifeSkills,
    recipes: RECIPES
  };
}

initDatabase();

const server = http.createServer(async (req, res) => {
  try {
    if (req.method === 'OPTIONS') {
      sendJson(res, 200, { ok: true });
      return;
    }

    const url = new URL(req.url ?? '/', `http://127.0.0.1:${PORT}`);
    const pathname = url.pathname;

    if (req.method === 'GET' && pathname === '/health') {
      sendJson(res, 200, { ok: true, db_path: DB_PATH });
      return;
    }

    // ログイン / 初回キャラクター自動作成
    if (req.method === 'POST' && pathname === '/api/auth/login') {
      const body = await readJsonBody(req);
      const rawName = String(body.name ?? 'Adventurer').trim().slice(0, 20) || 'Adventurer';
      const preferredJob = String(body.job ?? 'warrior').trim() || 'warrior';
      const now = new Date().toISOString();

      const charId = withTransaction(() => {
        const existingChar = db.prepare('SELECT id FROM characters WHERE name = ?').get(rawName) as
          | { id: string }
          | undefined;

        if (existingChar) {
          ensureLifeSkills(existingChar.id);
          // job は新規作成時の初期職業。既存キャラクターは保存済みの職業で再開する
          return existingChar.id;
        }

        const accId = newId();
        const newCharId = newId();
        db.prepare('INSERT INTO accounts (id, username, created_at) VALUES (?, ?, ?)').run(accId, rawName, now);
        db.prepare(`
          INSERT INTO characters
            (id, account_id, name, current_job, level, exp, gold, skill_points, learned_skills_json, zone_id, pos_x, pos_z, updated_at)
          VALUES (?, ?, ?, ?, 1, 0, 500, 2, '{}', 'starter_town', 0.0, 4.0, ?)
        `).run(newCharId, accId, rawName, preferredJob, now);

        ensureLifeSkills(newCharId);

        const starterWeapon = STARTER_WEAPONS[preferredJob] ?? 'iron_sword';
        db.prepare(`
          INSERT INTO inventories (id, character_id, item_id, quantity, is_equipped, equip_slot, options_json)
          VALUES (?, ?, ?, 1, 1, 'right_hand', '{}')
        `).run(newId(), newCharId, starterWeapon);

        addItemToInventory(newCharId, 'fishing_rod', 1);
        addItemToInventory(newCharId, 'iron_pickaxe', 1);
        addItemToInventory(newCharId, 'heal_potion', 3);

        db.prepare('INSERT INTO housing_plots (id, owner_id, room_level) VALUES (?, ?, 1)').run(newId(), newCharId);
        return newCharId;
      });

      sendJson(res, 200, { ok: true, ...getCharacterPayload(charId) });
      return;
    }

    // キャラクター状態保存（職業と位置のみ）
    // 所持金・レベル・EXPは報酬付与や取引所がDBを直接更新するため、ここでは上書きせず最新の所持金を返す
    if (req.method === 'POST' && pathname === '/api/character/save') {
      const body = await readJsonBody(req);
      const characterId = String(body.character_id ?? '');
      const now = new Date().toISOString();

      const gold = withTransaction(() => {
        const current = db.prepare('SELECT current_job, gold FROM characters WHERE id = ?').get(characterId) as
          | { current_job: string; gold: number }
          | undefined;
        if (!current) throw new Error('キャラクターが見つかりません');

        const nextJob = body.current_job !== undefined ? String(body.current_job) : current.current_job;
        if (nextJob !== current.current_job) {
          // 転職すると新しい職業の専用武器を持つため、前の武器は外して所持品に戻す
          db.prepare("UPDATE inventories SET is_equipped = 0 WHERE character_id = ? AND equip_slot = 'right_hand'").run(characterId);
        }

        db.prepare(`
          UPDATE characters
          SET current_job = ?,
              pos_x = COALESCE(?, pos_x),
              pos_z = COALESCE(?, pos_z),
              updated_at = ?
          WHERE id = ?
        `).run(
          nextJob,
          body.pos_x !== undefined ? Number(body.pos_x) : null,
          body.pos_z !== undefined ? Number(body.pos_z) : null,
          now,
          characterId
        );
        return current.gold;
      });

      sendJson(res, 200, { ok: true, gold });
      return;
    }

    // キャラクター＆インベントリ＆生活熟練度＆スキル取得
    if (req.method === 'GET' && pathname.startsWith('/api/character/')) {
      const characterId = pathname.replace('/api/character/', '');
      sendJson(res, 200, { ok: true, ...getCharacterPayload(characterId) });
      return;
    }

    // ドロップ・採集・釣り報酬付与（レベルアップ時にSP+2、生活熟練度も同時加算）
    if (req.method === 'POST' && pathname === '/api/inventory/grant') {
      const body = await readJsonBody(req);
      const characterId = String(body.character_id ?? '');
      const itemId = String(body.item_id ?? '');
      const quantity = Math.max(1, Number(body.quantity ?? 1));
      const addGold = Number(body.gold ?? 0);
      const addExp = Number(body.exp ?? 0);
      const lifeCategory = String(body.life_category ?? '');
      const lifeExp = Number(body.life_exp ?? 0);

      let lifeResult: { level: number; exp: number; leveled_up: boolean } | null = null;

      withTransaction(() => {
        if (itemId) {
          addItemToInventory(characterId, itemId, quantity);
        }
        if (addGold !== 0 || addExp !== 0) {
          const c = db.prepare('SELECT level, exp, gold, skill_points FROM characters WHERE id = ?').get(characterId) as
            | { level: number; exp: number; gold: number; skill_points: number }
            | undefined;
          if (c) {
            let nextLevel = c.level;
            let nextExp = c.exp + addExp;
            let gainedSp = 0;
            while (nextExp >= nextLevel * 100) {
              nextExp -= nextLevel * 100;
              nextLevel += 1;
              gainedSp += 2; // レベルアップごとにSP+2！
            }
            db.prepare('UPDATE characters SET level = ?, exp = ?, gold = ?, skill_points = ?, updated_at = ? WHERE id = ?').run(
              nextLevel,
              nextExp,
              Math.max(0, c.gold + addGold),
              c.skill_points + gainedSp,
              new Date().toISOString(),
              characterId
            );
          }
        }
        if (lifeCategory && lifeExp > 0 && (LIFE_SKILL_CATEGORIES as readonly string[]).includes(lifeCategory)) {
          lifeResult = addLifeSkillExp(characterId, lifeCategory, lifeExp);
        }
      });

      sendJson(res, 200, { ok: true, life_result: lifeResult, ...getCharacterPayload(characterId) });
      return;
    }

    // スキルツリー：SP振り分け（前提ノード＆最大ランクをサーバー側で厳密検証）
    if (req.method === 'POST' && pathname === '/api/skills/allocate') {
      const body = await readJsonBody(req);
      const characterId = String(body.character_id ?? '');
      const nodeId = String(body.node_id ?? '');
      const nodeDef = SKILL_NODES[nodeId];

      if (!nodeDef) {
        sendJson(res, 400, { ok: false, error: '不明なスキルノードです' });
        return;
      }

      withTransaction(() => {
        const c = db.prepare('SELECT skill_points, learned_skills_json FROM characters WHERE id = ?').get(characterId) as
          | { skill_points: number; learned_skills_json: string }
          | undefined;
        if (!c) throw new Error('キャラクターが見つかりません');

        const learned = parseLearnedSkills(c.learned_skills_json);
        const curRank = Number(learned[nodeId] ?? 0);
        if (curRank >= nodeDef.max_rank) {
          throw new Error('このスキルは既に最大ランクです');
        }
        if (c.skill_points < nodeDef.cost) {
          throw new Error(`SPが不足しています（必要: ${nodeDef.cost} SP）`);
        }
        if (nodeDef.requires_any && nodeDef.requires_any.length > 0) {
          const met = nodeDef.requires_any.some((reqNode) => Number(learned[reqNode.node_id] ?? 0) >= reqNode.min_rank);
          if (!met) {
            throw new Error('前提となる上位スキルノードを先に習得してください');
          }
        }

        learned[nodeId] = curRank + 1;
        db.prepare('UPDATE characters SET skill_points = ?, learned_skills_json = ?, updated_at = ? WHERE id = ?').run(
          c.skill_points - nodeDef.cost,
          JSON.stringify(learned),
          new Date().toISOString(),
          characterId
        );
      });

      sendJson(res, 200, { ok: true, ...getCharacterPayload(characterId) });
      return;
    }

    // スキルツリー：無料リセット（振ったSPを全額返還）
    if (req.method === 'POST' && pathname === '/api/skills/reset') {
      const body = await readJsonBody(req);
      const characterId = String(body.character_id ?? '');

      withTransaction(() => {
        const c = db.prepare('SELECT level FROM characters WHERE id = ?').get(characterId) as { level: number } | undefined;
        if (!c) throw new Error('キャラクターが見つかりません');
        // 初期SP 2 + (Lv - 1) * 2 を全額復元
        const totalSp = 2 + Math.max(0, c.level - 1) * 2;
        db.prepare("UPDATE characters SET skill_points = ?, learned_skills_json = '{}', updated_at = ? WHERE id = ?").run(
          totalSp,
          new Date().toISOString(),
          characterId
        );
      });

      sendJson(res, 200, { ok: true, ...getCharacterPayload(characterId) });
      return;
    }

    // 装備変更
    if (req.method === 'POST' && pathname === '/api/inventory/equip') {
      const body = await readJsonBody(req);
      const characterId = String(body.character_id ?? '');
      const inventoryId = String(body.inventory_id ?? '');

      const equippedItemId = withTransaction(() => {
        const target = db.prepare(
          'SELECT id, item_id, equip_slot FROM inventories WHERE id = ? AND character_id = ?'
        ).get(inventoryId, characterId) as { id: string; item_id: string; equip_slot: string } | undefined;

        if (!target || !target.equip_slot) {
          throw new Error('このアイテムは装備できません');
        }

        db.prepare('UPDATE inventories SET is_equipped = 0 WHERE character_id = ? AND equip_slot = ?').run(
          characterId,
          target.equip_slot
        );
        db.prepare('UPDATE inventories SET is_equipped = 1 WHERE id = ?').run(target.id);
        return target.item_id;
      });

      sendJson(res, 200, { ok: true, equipped_item_id: equippedItemId, ...getCharacterPayload(characterId) });
      return;
    }

    // クラフト実行（クラフト熟練度EXPも自動加算！）
    if (req.method === 'POST' && pathname === '/api/craft') {
      const body = await readJsonBody(req);
      const characterId = String(body.character_id ?? '');
      const recipeId = String(body.recipe_id ?? '');
      const recipe = RECIPES.find((r) => r.recipe_id === recipeId);
      if (!recipe) {
        sendJson(res, 400, { ok: false, error: 'レシピが存在しません' });
        return;
      }

      let craftLife = { level: 1, exp: 0, leveled_up: false };
      withTransaction(() => {
        for (const ing of recipe.ingredients) {
          consumeItemFromInventory(characterId, ing.item_id, ing.qty);
        }
        addItemToInventory(characterId, recipe.result_item_id, recipe.result_qty);
        craftLife = addLifeSkillExp(characterId, 'crafting', 25);
      });

      sendJson(res, 200, { ok: true, crafted: recipe.result_item_id, life_result: craftLife, ...getCharacterPayload(characterId) });
      return;
    }

    // マーケット出品一覧
    if (req.method === 'GET' && pathname === '/api/market') {
      const listings = db.prepare(`
        SELECT ml.id, ml.seller_id, ml.seller_name, ml.item_id, ml.quantity, ml.price_per_unit, ml.listed_at,
               m.name AS item_name, m.category, m.description
        FROM market_listings ml
        JOIN items_master m ON m.item_id = ml.item_id
        ORDER BY ml.listed_at DESC
        LIMIT 50
      `).all();
      sendJson(res, 200, { ok: true, listings });
      return;
    }

    // マーケット出品
    if (req.method === 'POST' && pathname === '/api/market/list') {
      const body = await readJsonBody(req);
      const characterId = String(body.character_id ?? '');
      const itemId = String(body.item_id ?? '');
      const quantity = Math.max(1, Number(body.quantity ?? 1));
      const pricePerUnit = Math.max(1, Number(body.price_per_unit ?? 50));

      withTransaction(() => {
        const seller = db.prepare('SELECT name FROM characters WHERE id = ?').get(characterId) as { name: string } | undefined;
        if (!seller) throw new Error('出品者が見つかりません');

        consumeItemFromInventory(characterId, itemId, quantity);
        db.prepare(`
          INSERT INTO market_listings (id, seller_id, seller_name, item_id, quantity, price_per_unit, options_json, listed_at)
          VALUES (?, ?, ?, ?, ?, ?, '{}', ?)
        `).run(newId(), characterId, seller.name, itemId, quantity, pricePerUnit, new Date().toISOString());
      });

      sendJson(res, 200, { ok: true, ...getCharacterPayload(characterId) });
      return;
    }

    // マーケット購入
    if (req.method === 'POST' && pathname === '/api/market/buy') {
      const body = await readJsonBody(req);
      const buyerId = String(body.buyer_id ?? '');
      const listingId = String(body.listing_id ?? '');

      withTransaction(() => {
        const listing = db.prepare('SELECT * FROM market_listings WHERE id = ?').get(listingId) as
          | { id: string; seller_id: string; item_id: string; quantity: number; price_per_unit: number }
          | undefined;
        if (!listing) throw new Error('この出品は既に購入されたか存在しません');

        const totalPrice = listing.quantity * listing.price_per_unit;
        const buyer = db.prepare('SELECT gold FROM characters WHERE id = ?').get(buyerId) as { gold: number } | undefined;
        if (!buyer) throw new Error('購入者が見つかりません');
        if (buyer.gold < totalPrice) throw new Error(`ゴールドが不足しています（必要: ${totalPrice}G）`);

        db.prepare('UPDATE characters SET gold = gold - ? WHERE id = ?').run(totalPrice, buyerId);
        db.prepare('UPDATE characters SET gold = gold + ? WHERE id = ?').run(totalPrice, listing.seller_id);
        db.prepare('DELETE FROM market_listings WHERE id = ?').run(listing.id);
        addItemToInventory(buyerId, listing.item_id, listing.quantity);
      });

      sendJson(res, 200, { ok: true, ...getCharacterPayload(buyerId) });
      return;
    }

    sendJson(res, 404, { ok: false, error: 'Not Found' });
  } catch (err) {
    const message = err instanceof Error ? err.message : String(err);
    sendJson(res, 400, { ok: false, error: message });
  }
});

server.listen(PORT, '127.0.0.1', () => {
  console.log(`[Eternia Backend] Running on http://127.0.0.1:${PORT}`);
  console.log(`[Eternia Backend] SQLite DB: ${DB_PATH}`);
});
