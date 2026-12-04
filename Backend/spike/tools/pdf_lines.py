"""背景 PDF から罫線（水平線・垂直線）と文字の位置を取り出し、配置データ作りの下書きに使う。

使い方（Mac のホストで。Python 標準ライブラリと poppler の pdftotext だけを使う）:
    python3 -I Backend/spike/tools/pdf_lines.py <背景PDF>

出力：
    H y x1-x2   … 水平線（y と x の範囲。単位 pt、原点は左下）
    V x y1-y2   … 垂直線
    W x1 y_top x2 y_bottom 文字  … pdftotext -bbox の文字（y は左下原点に変換済み）

Excel（Mac / Quartz）が書き出した PDF の、q/Q・cm・m/l/re・S/f だけを解釈する簡易パーサ。
曲線や複雑な変換は扱わない。罫線の位置を知るための道具で、本番のコードではない。
"""
import re
import subprocess
import sys
import zlib


def mul(a, b):
    # 行列 [a b c d e f] の積（PDF の cm と同じ並び）
    return [
        a[0] * b[0] + a[1] * b[2], a[0] * b[1] + a[1] * b[3],
        a[2] * b[0] + a[3] * b[2], a[2] * b[1] + a[3] * b[3],
        a[4] * b[0] + a[5] * b[2] + b[4], a[4] * b[1] + a[5] * b[3] + b[5],
    ]


def apply(m, x, y):
    return (m[0] * x + m[2] * y + m[4], m[1] * x + m[3] * y + m[5])


def content_streams(data):
    for m in re.finditer(rb"stream\r?\n", data):
        start = m.end()
        end = data.find(b"endstream", start)
        try:
            yield zlib.decompress(data[start:end]).decode("latin1")
        except zlib.error:
            continue


TOKEN = re.compile(r"\((?:\\.|[^\\)])*\)|<[^>]*>|\[[^\]]*\]|/[^\s/\[\]()<>]+|[-+]?\d*\.?\d+|[A-Za-z'\"*]+")


def segments(text):
    ctm = [1, 0, 0, 1, 0, 0]
    stack = []
    nums = []
    path = []  # [(x1,y1,x2,y2)]
    cur = None
    in_text = False
    out = []
    for tok in TOKEN.findall(text):
        if re.fullmatch(r"[-+]?\d*\.?\d+", tok):
            nums.append(float(tok))
            continue
        op = tok
        if op == "BT":
            in_text = True
        elif op == "ET":
            in_text = False
        elif in_text:
            pass
        elif op == "q":
            stack.append(ctm[:])
        elif op == "Q":
            ctm = stack.pop() if stack else [1, 0, 0, 1, 0, 0]
        elif op == "cm" and len(nums) >= 6:
            ctm = mul(nums[-6:], ctm)
        elif op == "m" and len(nums) >= 2:
            cur = apply(ctm, nums[-2], nums[-1])
        elif op == "l" and len(nums) >= 2 and cur:
            nxt = apply(ctm, nums[-2], nums[-1])
            path.append((*cur, *nxt))
            cur = nxt
        elif op == "re" and len(nums) >= 4:
            x, y, w, h = nums[-4:]
            pts = [apply(ctm, x, y), apply(ctm, x + w, y), apply(ctm, x + w, y + h), apply(ctm, x, y + h)]
            path.append(("rect", pts))
        elif op in ("S", "s", "f", "F", "f*", "B", "b"):
            for seg in path:
                if seg[0] == "rect":
                    pts = seg[1]
                    xs = [p[0] for p in pts]
                    ys = [p[1] for p in pts]
                    w, h = max(xs) - min(xs), max(ys) - min(ys)
                    # 細い塗りつぶし矩形は罫線として扱う
                    if op.startswith("f") or op == "F":
                        if h < 2.5 and w > 3:
                            out.append(("H", (min(ys) + max(ys)) / 2, min(xs), max(xs)))
                        elif w < 2.5 and h > 3:
                            out.append(("V", (min(xs) + max(xs)) / 2, min(ys), max(ys)))
                    else:
                        out += [("H", min(ys), min(xs), max(xs)), ("H", max(ys), min(xs), max(xs)),
                                ("V", min(xs), min(ys), max(ys)), ("V", max(xs), min(ys), max(ys))]
                else:
                    x1, y1, x2, y2 = seg
                    if abs(y1 - y2) < 0.3 and abs(x1 - x2) > 1:
                        out.append(("H", y1, min(x1, x2), max(x1, x2)))
                    elif abs(x1 - x2) < 0.3 and abs(y1 - y2) > 1:
                        out.append(("V", x1, min(y1, y2), max(y1, y2)))
            path = []
            cur = None
        elif op == "n":
            path = []
            cur = None
        nums = []
    return out


def merge(segs, kind):
    # 同じ座標で連続する線分をまとめる
    rows = {}
    for k, c, a, b in segs:
        if k != kind:
            continue
        rows.setdefault(round(c, 1), []).append((a, b))
    merged = []
    for c, spans in sorted(rows.items(), reverse=(kind == "H")):
        spans.sort()
        s, e = spans[0]
        for a, b in spans[1:]:
            if a <= e + 1.5:
                e = max(e, b)
            else:
                merged.append((c, s, e))
                s, e = a, b
        merged.append((c, s, e))
    return merged


def words(path):
    xml = subprocess.run(["pdftotext", "-bbox", path, "-"], capture_output=True, text=True).stdout
    height = float(re.search(r'<page width="[\d.]+" height="([\d.]+)"', xml).group(1))
    for m in re.finditer(r'xMin="([\d.]+)" yMin="([\d.]+)" xMax="([\d.]+)" yMax="([\d.]+)">([^<]*)</word>', xml):
        x1, y1, x2, y2, t = m.groups()
        yield float(x1), height - float(y1), float(x2), height - float(y2), t


def main(path):
    data = open(path, "rb").read()
    segs = []
    for text in content_streams(data):
        segs += segments(text)
    for c, a, b in merge(segs, "H"):
        if b - a > 4:
            print(f"H {c:6.1f}  {a:6.1f}-{b:6.1f}")
    for c, a, b in merge(segs, "V"):
        if b - a > 4:
            print(f"V {c:6.1f}  {a:6.1f}-{b:6.1f}")
    for x1, yt, x2, yb, t in sorted(words(path), key=lambda w: (-w[1], w[0])):
        print(f"W {x1:6.1f} {yt:6.1f} {x2:6.1f} {yb:6.1f} {t}")


if __name__ == "__main__":
    main(sys.argv[1])
