# 見本の HTML に、絵とフォントを入れて、1つのファイルにする。使い方：python3 docs/samples/build.py slack.html 出す先.html
import base64, io, os, re, sys
from PIL import Image
here = os.path.dirname(os.path.abspath(__file__))
s = open(os.path.join(here, sys.argv[1]), encoding="utf8").read()
def data(path):
    im = Image.open(path).convert("RGBA")
    im = im.crop(im.getbbox())
    im = im.crop((0, 0, im.width, min(im.height, im.width)))
    im.thumbnail((600, 600))
    b = io.BytesIO(); im.save(b, "WEBP", quality=82)
    return "data:image/webp;base64," + base64.b64encode(b.getvalue()).decode()
art = re.search(r"const ART=\{(.*?)\};", s).group(1)
s = s.replace("const ART={" + art + "};", "const ART={" + re.sub(r'"(\w+)"', lambda m: '"' + data(os.path.join(here, "../../godot/art", m[1] + ".png")) + '"', art) + "};")
s = s.replace('"../../godot/art/"+ART[k]+".png"', "ART[k]")
f = "../../godot/fonts/ShipporiMinchoB1-Bold.woff2"
s = s.replace(f, "data:font/woff2;base64," + base64.b64encode(open(os.path.join(here, f), "rb").read()).decode())
open(sys.argv[2], "w", encoding="utf8").write(s)
