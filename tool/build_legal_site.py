"""약관 문서(docs/*.md)를 웹 페이지(hosting/*.html)로 바꾸는 도구.

왜 필요한가:
  앱스토어에 앱을 올리려면 '개인정보 처리방침'을 볼 수 있는 웹 주소가 있어야 한다.
  글은 이미 docs/ 에 있고 앱도 그 파일을 그대로 읽어 보여 준다.
  같은 글을 웹용으로 따로 적어 두면 한쪽만 고치는 실수가 생기므로,
  이 도구가 docs/ 의 글을 읽어 웹 페이지를 새로 만든다. 글은 docs/ 에서만 고친다.

쓰는 법:
  python3 tool/build_legal_site.py
  (firebase deploy --only hosting 을 하면 firebase.json 의 predeploy 가 이 도구를 먼저 돌린다)

따로 설치할 것은 없다. 파이썬 기본 기능만 쓴다.

앱 화면(lib/legal/legal_doc_page.dart)과 같게 맞춘 규칙:
  - 맨 위 '# 제목' 줄과 '> 초안입니다…' 안내 줄은 빼고, 제목은 아래 PAGES 에 적은 것을 쓴다.
  - '[확인 필요: 출시일]' 처럼 아직 정하지 않은 칸은 '출시일 미정'으로 보여 준다.
"""

import html
import re
from pathlib import Path

# 이 파일(tool/build_legal_site.py)에서 한 칸 위가 저장소 맨 위 폴더다.
ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "hosting"

# (웹 주소에 쓰는 이름, 화면 제목, 원본 글) 세 개.
# 주소는 https://<프로젝트>.web.app/privacy 처럼 된다.
PAGES = [
    ("privacy", "개인정보 처리방침", "docs/privacy-policy.md"),
    ("terms", "서비스 이용약관", "docs/terms-of-service.md"),
    ("location", "위치기반서비스 이용약관", "docs/location-terms.md"),
]


def inline(text: str) -> str:
    """한 줄 안의 꾸밈(굵게, 코드, 링크)을 HTML 로 바꾼다."""
    # 아직 정하지 않은 칸: '[확인 필요: X]' → 'X 미정', '[확인 필요]' → '미정'
    text = re.sub(
        r"\[확인 필요(?::\s*([^\]]+))?\]",
        lambda m: f"{m.group(1)} 미정" if m.group(1) else "미정",
        text,
    )
    # 글에 들어 있는 <, >, & 가 HTML 로 읽히지 않게 먼저 바꿔 둔다(안전장치).
    text = html.escape(text, quote=False)
    # [글자](주소) → 링크
    text = re.sub(r"\[([^\]]+)\]\((https?://[^)]+)\)", r'<a href="\2">\1</a>', text)
    # 그냥 적힌 주소(https://…)도 누를 수 있게. 이미 링크가 된 주소(앞에 " 나 > 가 있음)는 건너뛴다.
    text = re.sub(r'(?<![">])(https?://[^\s<|]+)', r'<a href="\1">\1</a>', text)
    # **굵게** 와 `코드`
    text = re.sub(r"\*\*([^*]+)\*\*", r"<strong>\1</strong>", text)
    text = re.sub(r"`([^`]+)`", r"<code>\1</code>", text)
    return text


def cells(row: str) -> list[str]:
    """표 한 줄 '| a | b |' 을 ['a', 'b'] 로 나눈다."""
    return [c.strip() for c in row.strip().strip("|").split("|")]


def to_html(markdown: str) -> str:
    """글 전체를 HTML 본문으로 바꾼다. 우리 문서에 나오는 모양만 다룬다."""
    lines = markdown.splitlines()
    out: list[str] = []
    i = 0
    while i < len(lines):
        line = lines[i].rstrip()

        # 빈 줄, 맨 위 제목(# ), 초안 안내(> )는 넘어간다.
        if not line.strip() or line.startswith("> ") or re.match(r"^# ", line):
            i += 1
            continue

        # 작은 제목: '## ' 은 h2, '### ' 부터는 h3
        m = re.match(r"^(#{2,}) (.+)$", line)
        if m:
            tag = "h2" if len(m.group(1)) == 2 else "h3"
            out.append(f"<{tag}>{inline(m.group(2))}</{tag}>")
            i += 1
            continue

        # 표: '|' 로 시작하는 줄이 이어지는 동안 모은다.
        # 첫 줄이 머리글, 둘째 줄('|---|---|')은 구분선이라 버린다.
        if line.lstrip().startswith("|"):
            rows = []
            while i < len(lines) and lines[i].lstrip().startswith("|"):
                row = cells(lines[i])
                if not all(re.fullmatch(r":?-+:?", c) for c in row):
                    rows.append(row)
                i += 1
            head, body = rows[0], rows[1:]
            out.append('<div class="table"><table><thead><tr>')
            out.extend(f"<th>{inline(c)}</th>" for c in head)
            out.append("</tr></thead><tbody>")
            for row in body:
                out.append("<tr>" + "".join(f"<td>{inline(c)}</td>" for c in row) + "</tr>")
            out.append("</tbody></table></div>")
            continue

        # 목록: '- ' 는 점 목록(ul), '1. ' 은 번호 목록(ol). 같은 종류가 이어지는 동안 모은다.
        for tag, pattern in (("ul", r"^\s*[-*] (.+)$"), ("ol", r"^\s*\d+\. (.+)$")):
            if re.match(pattern, line):
                out.append(f"<{tag}>")
                while i < len(lines) and (m := re.match(pattern, lines[i])):
                    out.append(f"<li>{inline(m.group(1))}</li>")
                    i += 1
                out.append(f"</{tag}>")
                break
        else:
            # 위의 어느 것도 아니면 보통 문단이다.
            # '시행일: …' 줄은 제목 아래 작은 글씨로 보이게 표시만 달아 둔다.
            cls = ' class="date"' if line.startswith("시행일:") else ""
            out.append(f"<p{cls}>{inline(line)}</p>")
            i += 1

    return "\n".join(out)


# 모든 페이지가 함께 쓰는 틀. {title} 과 {body} 자리에 내용이 들어간다.
# 색은 폰이 라이트 모드면 밝게, 다크 모드면 어둡게 저절로 바뀐다(prefers-color-scheme).
# CSS 의 중괄호는 파이썬 format 과 겹치지 않게 두 번({{ }}) 적는다.
TEMPLATE = """<!DOCTYPE html>
<html lang="ko">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{title} | JUMP</title>
<style>
:root {{ --bg:#fff; --text:#111; --sub:#6b6b6b; --line:#e5e5e5; --head:#f6f6f6; }}
@media (prefers-color-scheme: dark) {{
  :root {{ --bg:#0f0f0f; --text:#f2f2f2; --sub:#9a9a9a; --line:#2a2a2a; --head:#1a1a1a; }}
}}
* {{ box-sizing:border-box; }}
body {{ margin:0; background:var(--bg); color:var(--text);
  font-family:-apple-system,BlinkMacSystemFont,"Apple SD Gothic Neo","Noto Sans KR",sans-serif;
  font-size:16px; line-height:1.7; word-break:keep-all; overflow-wrap:anywhere; }}
main {{ max-width:760px; margin:0 auto; padding:40px 20px 80px; }}
.brand {{ font-weight:800; letter-spacing:.04em; color:var(--text); text-decoration:none; }}
h1 {{ font-size:28px; line-height:1.3; margin:24px 0 4px; }}
h2 {{ font-size:19px; margin:40px 0 8px; }}
h3 {{ font-size:16px; margin:28px 0 8px; }}
p {{ margin:8px 0; }}
.date {{ color:var(--sub); font-size:14px; margin-top:0; }}
ul, ol {{ margin:8px 0; padding-left:22px; }}
li {{ margin:4px 0; }}
a {{ color:inherit; }}
code {{ font-family:inherit; }}
.table {{ overflow-x:auto; margin:12px 0; border:1px solid var(--line); border-radius:8px; }}
table {{ border-collapse:collapse; width:100%; min-width:520px; font-size:14px; line-height:1.55; }}
th, td {{ text-align:left; vertical-align:top; padding:10px 12px; border-bottom:1px solid var(--line); }}
th {{ background:var(--head); white-space:nowrap; }}
tr:last-child td {{ border-bottom:0; }}
nav {{ margin-top:56px; padding-top:20px; border-top:1px solid var(--line); font-size:14px; color:var(--sub); }}
nav a {{ margin-right:16px; }}
.list a {{ display:block; padding:16px 0; border-bottom:1px solid var(--line); text-decoration:none; font-weight:600; }}
</style>
</head>
<body>
<main>
<a class="brand" href="/">JUMP</a>
<h1>{title}</h1>
{body}
<nav>{nav}</nav>
</main>
</body>
</html>
"""


def main() -> None:
    OUT.mkdir(exist_ok=True)

    # 페이지 맨 아래에 넣는 '다른 문서로 가기' 줄.
    nav = "".join(f'<a href="/{slug}">{title}</a>' for slug, title, _ in PAGES)

    for slug, title, source in PAGES:
        body = to_html((ROOT / source).read_text(encoding="utf-8"))
        page = TEMPLATE.format(title=title, body=body, nav=nav)
        (OUT / f"{slug}.html").write_text(page, encoding="utf-8")
        print(f"만듦: hosting/{slug}.html  ←  {source}")

    # 첫 화면(주소 뒤에 아무것도 안 붙였을 때): 문서 세 개의 목록.
    links = "".join(f'<a href="/{slug}">{title}</a>' for slug, title, _ in PAGES)
    index = TEMPLATE.format(title="약관 및 정책", body=f'<div class="list">{links}</div>', nav="")
    (OUT / "index.html").write_text(index, encoding="utf-8")
    print("만듦: hosting/index.html")


if __name__ == "__main__":
    main()
