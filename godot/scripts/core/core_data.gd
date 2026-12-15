extends RefCounted
# 自動で作ったファイル（godot/tools/export_data.cjs）。手で直さない。company-core.js の表を変えたら作り直す

const dungeonSizes = {"1":{"name":"小","cells":20,"base":92,"capacity":32},"2":{"name":"中","cells":30,"base":150,"capacity":64},"3":{"name":"大","cells":40,"base":220,"capacity":96}}
const FIRST_BUILD = {"kind":"cave","size":1}
const MAX_SIZE = 3
const dungeonKinds = {"cave":{"name":"洞くつ","verb":"穴を掘る","factors":{"plains":1,"forest":0.8,"mountain":0.62,"swamp":0.95,"coast":0.9},"rocks":true,"hint":"安い・暗い・岩あり"},"tower":{"name":"塔","verb":"建物を建てる","factors":{"plains":1.5,"forest":1.7,"mountain":2.1,"swamp":1.9,"coast":1.7},"lit":true,"luxury":true,"hint":"高い・自由・豪華"},"ruin":{"name":"廃墟","verb":"廃墟を使う","factors":{"plains":1.1,"forest":1.1,"mountain":1.1,"swamp":1.1,"coast":1.1},"fixed":true,"hint":"形は決まっていて内装だけ変えられる"}}
const LUXURY_JOY = 1.4
const RUIN_AWARENESS = 60
const roomParts = {"path":{"name":"床","cost":0,"stress":0.35,"paint":true,"hint":"掘った床。ドラッグで掘れる。1マス幅は細い通路（せまくてストレスがたまる）、2マス幅以上に広げた所は部屋（歩きやすい）"},"torch":{"name":"たいまつ","cost":2,"stress":0.1,"room":true,"hint":"まわり3マスを明るくする。暗いとストレスがたまる。素材2"},"lair":{"name":"魔物の巣","cost":0,"stress":0.2,"room":true,"hint":"魔物のすみか。魔物は巣にとどまらず、まわり6歩をうろついて、出会った冒険者と戦う（赤くうすい所）。巣が多いと魔物が分かれる（札は巣ごとの数）。4歩以内にほかの巣や見張りがあると仲間を呼んで強くなる（点線でつながる）。強すぎる冒険者からはかくれる"},"spring":{"name":"回復の泉","cost":8,"stress":0,"room":true,"hint":"通った冒険者の体力が半分もどり、ストレスもへる。ボスの部屋の手前（4マス以内）に置くと、形の評価が大きく上がる。素材8"},"secret":{"name":"隠し扉","cost":6,"stress":0.35,"hint":"見つけるまでは壁に見える通り道。探検ずきがよく見つけ、見つけるとわくわくする。奥に宝をかくそう。素材6"},"pit":{"name":"落とし穴","cost":6,"stress":0.35,"hint":"はじめてふむと落ちて少しけがをし、入口まで もどされる（もう一度歩くのでストレス）。見ぬかれることもある。素材6"},"key":{"name":"鍵","cost":3,"stress":0.06,"room":true,"hint":"鍵の台。ここを通った冒険者は鍵を手に入れ、鍵の扉を通れる。扉より入口側に置こう。素材3"},"door":{"name":"鍵の扉","cost":4,"stress":0.3,"hint":"鍵を持っている人だけが通れる。扉の先にボスや宝を置くと、冒険者は鍵をさがして歩き回る。素材4"},"guard":{"name":"見張り","cost":0,"stress":0.2,"room":true,"hint":"魔物がまわり3マスを見回る。近くを歩く冒険者と、ときどき出くわして戦う。弱った冒険者をねらい、宝を持って帰る人を追いかける。帰り道に置くと宝を守れる"},"bench":{"name":"休けい所","cost":3,"stress":0,"room":true,"hint":"ベンチでひと休み。はじめて通るとストレスがへり、体力も少しもどる。長い道のとちゅうに置こう。素材3"},"decor":{"name":"かざり","cost":4,"stress":0,"room":true,"hint":"像や絵のかざり。見るとわくわくし、まわり2マスは落ちつく（ストレスがへる）。素材4"},"sign":{"name":"道しるべ","cost":2,"stress":0.2,"hint":"分かれ道の案内。冒険者は見えた物しか知らないが、道しるべを見るといちばん近い宝箱の場所が分かる。行き止まりでもイライラしにくい。素材2"},"tunnel":{"name":"魔物の抜け道","cost":2,"stress":0,"paint":true,"monster":true,"hint":"魔物だけが通れる細い道（冒険者には壁に見える）。はなれた巣や見張り・ボスの部屋をつなぐと、魔物がすぐ助けに来る。見張りは抜け道を通って見回る。素材2"},"trap":{"name":"ワナ","cost":5,"stress":2,"hint":"冒険者の体力をけずる。こわいのでストレスもたまる。素材5"},"boss":{"name":"ボス","cost":0,"stress":0.3,"only":true,"room":true,"hint":"ボスが待つマス。1つだけ。置き直すと前の場所は床になる"},"treasure":{"name":"宝箱","cost":0,"stress":0.1,"room":true,"hint":"宝箱を置くマス。いくつでも置ける（中身はすべての宝箱で分け合う）。冒険者は宝箱を目ざして進む"},"entrance":{"name":"入口","cost":0,"stress":0,"only":true,"hint":"冒険者が入ってくる所。使える広さのふちに1つだけ。置き直すと前の入口は床になる"}}
const PART_STEPS = [{"id":"start","parts":["entrance","path","treasure","boss","lair"]},{"id":"light","parts":["torch"]},{"id":"monsters","parts":["guard"]},{"id":"comfort","parts":["spring","bench","decor","sign"]},{"id":"tricks","parts":["trap","pit","secret","key","door","tunnel"]}]
const LICENSES = {"trapper":{"name":"トラップ設置免許","stat":"dex","need":3,"fee":20,"parts":["trap","pit"],"hint":"ワナと落とし穴を置ける"},"architect":{"name":"ダンジョン建築士","stat":"wis","need":4,"fee":30,"parts":["secret","key","door"],"hint":"隠し扉・鍵・鍵の扉を置ける"},"beastkeeper":{"name":"魔物管理者","stat":"str","need":4,"fee":25,"parts":["tunnel"],"hint":"魔物の抜け道を置ける"},"poisonB":{"name":"毒物取扱者 乙種","stat":"wis","need":5,"fee":30,"needs":"trapper","forge":{"parts":["trap","pit"],"level":1},"hint":"製作部で、ワナと落とし穴を1段目まで きたえられる"},"poisonA":{"name":"毒物取扱者 甲種","stat":"wis","need":7,"fee":45,"needs":"poisonB","forge":{"parts":["trap","pit"],"level":2},"hint":"製作部で、ワナと落とし穴を2段目まで きたえられる"},"boki3":{"name":"魔商簿記 3級","stat":"wis","need":3,"fee":15,"place":"finance","books":1,"hint":"来月の魂のねだんが数字でわかり、魂が3%高く売れる"},"boki2":{"name":"魔商簿記 2級","stat":"wis","need":5,"fee":25,"needs":"boki3","place":"finance","books":2,"hint":"魂が6%高く売れる（3級のこともできる）"},"boki1":{"name":"魔商簿記 1級","stat":"wis","need":7,"fee":40,"needs":"boki2","place":"finance","books":3,"hint":"魂が10%高く売れ、維持費も5%へる（2級のこともできる）"}}
const LICENSE_IDS = ["trapper","architect","beastkeeper","poisonB","poisonA","boki3","boki2","boki1"]
const DANGER_STEPS = [55,75]
const STORE_ROLES = {"easy":{"name":"やさしい店","hint":"人数と口コミでかせぐ"},"usual":{"name":"ふつうの店","hint":"人数と魂のバランス"},"hunt":{"name":"狩り場","hint":"強い冒険者と、いい魂をねらう"}}
const ROLE_SYNERGY = 3
const SPRING_NEAR = 4
const ENTRANCE_COST = 20
const TEMPLATE_COST = 6
const SIMPLE_TEMPLATE_COST = 4
const BEGINNER_MONTHS = 3
const GRID_W = 50
const GRID_H = 50
const GRID_CELLS = 2500
