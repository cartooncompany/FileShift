import json
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

import pillow_heif
import pymupdf as pdf
from PIL import Image, ImageDraw, ImageFont


def job(kind, action, files, value="", text=""):
    out = Path(tempfile.mkdtemp(dir=root))
    req = {
        "kind": kind,
        "action": action,
        "files": [str(p) for p in files],
        "value": value,
        "text": text,
        "dest": str(out),
    }
    p = subprocess.run(
        [
            "/usr/bin/sandbox-exec",
            "-p",
            "(version 1)(allow default)(deny network-outbound (remote ip))",
            sys.executable,
            "-I",
            "offline.py",
        ],
        input=json.dumps(req),
        text=True,
        capture_output=True,
        check=False,
    )
    if p.returncode or not list(out.iterdir()):
        print("FAIL", action, p.stdout, p.stderr[-600:], flush=True)
        errors.append(action)
        return None
    print("PASS", action, flush=True)
    return next(out.iterdir())


pillow_heif.register_heif_opener()
errors = []
with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    img = root / "test.png"
    im = Image.new("RGB", (640, 240), "white")
    ImageDraw.Draw(im).text(
        (40, 50),
        "FileShift 2026",
        font=ImageFont.truetype("/System/Library/Fonts/Helvetica.ttc", 65),
        fill="black",
    )
    im.save(img)
    src = root / "test.pdf"
    doc = pdf.open()
    doc.new_page(width=640, height=240).insert_image(
        (0, 0, 640, 240), filename=str(img)
    )
    doc.save(src)
    for action in [
        "OCR",
        "검색 PDF",
        "PDF 압축",
        "그림 추출",
        "암호 설정",
        "쪽 번호",
        "쪽 선택",
        "워터마크",
    ]:
        path = job("pdf", action, [src], "1" if action == "쪽 선택" else "sample")
        if path and action == "검색 PDF":
            assert "2026" in pdf.open(path)[0].get_text()
        if path and action == "암호 설정":
            assert pdf.open(path).authenticate("sample")
    table = pdf.open()
    page = table.new_page()
    for n in (40, 140, 240):
        page.draw_line((40, n), (240, n))
        page.draw_line((n, 40), (n, 240))
    for i in range(2):
        for j in range(2):
            page.insert_text((60 + i * 100, 80 + j * 100), str(i + j))
    table.save(root / "grid.pdf")
    job("pdf", "표 추출", [root / "grid.pdf"])
    word = job("pdf", "서식 Word", [root / "grid.pdf"])
    if word:
        from docx import Document

        assert Document(word).tables
    for a in [
        "크기 조절",
        "정보 삭제",
        "AI 확대",
        "배경 제거",
        "AVIF",
        "HEIC",
        "WEBP",
        "OCR",
        "GIF",
        "BMP",
        "사진 압축",
    ]:
        path = job("photo", a, [img], "300")
        if path and a != "OCR":
            Image.open(path).load()
    txt = root / "text.md"
    txt.write_text("# FileShift\n\nI love winter.")
    job("office", "EPUB", [txt])
    job("office", "DOCX", [txt])
    csv = root / "data.csv"
    csv.write_text("name,count\n서울,3")
    sheet = job("office", "XLSX", [csv])
    if sheet:
        job("office", "CSV", [sheet])
    from pptx import Presentation

    slides = Presentation()
    slides.slides.add_slide(slides.slide_layouts[0]).shapes.title.text = "FileShift"
    presentation = root / "sample.pptx"
    slides.save(presentation)
    job("office", "PNG", [presentation])
    job("office", "PDF", [presentation])
    job("office", "PDF", [sheet])
    epub = job("office", "EPUB", [txt])
    if epub:
        job("office", "TXT", [epub])
    vector = root / "test.svg"
    vector.write_text(
        '<svg xmlns="http://www.w3.org/2000/svg" width="100" height="100"><rect width="100" height="100" fill="red"/></svg>'
    )
    job("photo", "PNG", [vector])
    mov = root / "clip.mov"
    subprocess.run(
        [
            shutil.which("ffmpeg"),
            "-v",
            "error",
            "-f",
            "lavfi",
            "-i",
            "color=size=64x64",
            "-f",
            "lavfi",
            "-i",
            "anullsrc",
            "-t",
            "0.3",
            mov,
        ],
        check=True,
    )
    for a in [
        "이어 붙이기",
        "GIF",
        "720p",
        "1080p",
        "영상 압축",
        "영상 자르기",
        "음원 자르기",
        "WEBM",
        "MKV",
        "AVI",
        "OPUS",
        "OGG",
        "AAC",
    ]:
        job("media", a, [mov, mov] if a == "이어 붙이기" else [mov], "0-0.2")
    speech = root / "voice.aiff"
    subprocess.run(
        [
            "say",
            "-v",
            "Samantha",
            "-o",
            speech,
            "This is a test of local speech recognition. Welcome to File Shift.",
        ],
        check=True,
    )
    job("speech", "SRT", [speech])
    for a in ["요약", "번역"]:
        f = job("ai", a, [txt], "Korean", "We are going to Seoul tomorrow by train.")
        if f:
            result = f.read_text()
            assert any("가" <= c <= "힣" for c in result) and "<think>" not in result
            print(result[:100])
if errors:
    raise SystemExit(str(errors))
