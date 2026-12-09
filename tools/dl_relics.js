// 下载藏品原图：https://torappu.prts.wiki/assets/roguelike_topic_itempic/<iconId>.png
const fs = require('fs');
const path = require('path');
const https = require('https');

const ROOT = 'D:\\游戏\\Arknights：无际纷争拟合';
const OUT_G = path.join(ROOT, 'godot', 'Assets', 'Relics');
const OUT_W = path.join(ROOT, 'assets', 'relics');
fs.mkdirSync(OUT_G, { recursive: true });
fs.mkdirSync(OUT_W, { recursive: true });

const list = JSON.parse(fs.readFileSync(path.join(ROOT, 'tools', 'relic_map.json'), 'utf8'));
const FIX = { '封神榜': '封神令' };
const NAME_FIX_ICON = { '封神榜': null }; // 下面单独补

function get(url) {
  return new Promise((resolve, reject) => {
    const req = https.get(url, {
      headers: {
        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
        Referer: 'https://prts.wiki/',
      },
    }, (res) => {
      const chunks = [];
      res.on('data', (c) => chunks.push(c));
      res.on('end', () => resolve({ code: res.statusCode, buf: Buffer.concat(chunks) }));
    });
    req.on('error', reject);
    req.setTimeout(20000, () => req.destroy(new Error('timeout')));
  });
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

(async () => {
  for (const item of list) {
    if (!item.iconId) {
      console.log(`skip ◆${item.no} ${item.name} (no iconId)`);
      continue;
    }
    const url = `https://torappu.prts.wiki/assets/roguelike_topic_itempic/${item.iconId}.png`;
    try {
      const { code, buf } = await get(url);
      if (code !== 200 || buf.length < 200) {
        console.log(`fail ◆${item.no} ${item.name} code=${code} bytes=${buf.length}`);
        continue;
      }
      fs.writeFileSync(path.join(OUT_G, `${item.no}.png`), buf);
      fs.writeFileSync(path.join(OUT_W, `${item.no}.png`), buf);
      console.log(`ok   ◆${item.no} ${item.name} <- ${item.iconId} ${buf.length}B`);
    } catch (e) {
      console.log(`err  ◆${item.no} ${item.name} ${e.message}`);
    }
    await sleep(350);
  }
  // 封神榜 -> 封神令
  try {
    const { code, buf } = await get('https://torappu.prts.wiki/assets/roguelike_topic_itempic/rogue_1_relic_a07.png');
    console.log('封神令 probe', code, buf.length);
  } catch (e) { console.log('probe err', e.message); }
})();
