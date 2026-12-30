import json
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path.home() / "Library/Application Support/FileShift"
MODELS = ROOT / "models"
FF = next(
    (
        Path(p) / "ffmpeg"
        for p in ["/opt/homebrew/bin", "/usr/local/bin"]
        if (Path(p) / "ffmpeg").exists()
    ),
    None,
)


def execute(*args):
    return subprocess.run(args, check=True, capture_output=True).stdout


def recognize(image):
    tool = Path(__file__).with_name("ocr")
    if not tool.exists():
        tool = Path(__file__).parent / ".build/ocr"
    return json.loads(execute(tool, image))


def read_pages(expr, count):
    pages = []
    for part in expr.split(","):
        start, sep, end = part.strip().partition("-")
        a, b = int(start), int(end if sep else start)
        if not 1 <= a <= b <= count:
            raise ValueError("페이지 범위를 확인하세요.")
        pages.extend(range(a - 1, b))
    return pages


def pdf_job(src, action, value, dest):
    import pymupdf as fitz

    doc = fitz.open(src)
    if doc.needs_pass:
        raise ValueError("잠금 해제된 PDF가 필요합니다.")
    if action == "서식 Word":
        from pdf2docx import Converter

        converter = Converter(str(src))
        try:
            converter.convert(str(dest / "layout.docx"), ignore_page_error=False)
        finally:
            converter.close()
        return
    if action in ("쪽 선택", "쪽 삭제"):
        pages = read_pages(value, len(doc))
        if action == "쪽 삭제":
            pages = [n for n in range(len(doc)) if n not in pages]
        if not pages:
            raise ValueError("최소 한 페이지를 남겨 주세요.")
        doc.select(pages)
    elif action == "암호 설정":
        if len(value.encode()) > 40:
            raise ValueError("암호는 UTF-8 기준 최대 40바이트입니다.")
        import secrets

        doc.save(
            dest / "locked.pdf",
            encryption=fitz.PDF_ENCRYPT_AES_256,
            user_pw=value,
            owner_pw=secrets.token_urlsafe(24),
        )
        return
    elif action == "표 추출":
        from openpyxl import Workbook

        book = Workbook()
        book.remove(book.active)
        for page in doc:
            for table in page.find_tables().tables:
                sheet = book.create_sheet(
                    f"p{page.number + 1}-{len(book.sheetnames) + 1}"
                )
                for row in table.extract():
                    sheet.append(row)
                    for cell in sheet[sheet.max_row]:
                        if cell.data_type == "f":
                            cell.data_type = "s"
        if not book.sheetnames:
            raise ValueError("표를 찾지 못했습니다.")
        book.save(dest / "tables.xlsx")
        return
    elif action == "그림 추출":
        seen = set()
        for page in doc:
            for image in page.get_images():
                ref = image[0]
                if ref not in seen:
                    data = doc.extract_image(ref)
                    (dest / f"image-{ref}.{data['ext']}").write_bytes(data["image"])
                    seen.add(ref)
        if not seen:
            raise ValueError("내장 이미지가 없습니다.")
        return
    elif action in ("OCR", "검색 PDF"):
        text = []
        with tempfile.TemporaryDirectory() as tmp:
            image = Path(tmp) / "page.png"
            for page in doc:
                if page.get_text().strip():
                    text.append(page.get_text())
                    continue
                page.remove_rotation()
                page.get_pixmap(dpi=180).save(str(image))
                for line in recognize(image):
                    text.append(line["text"])
                    w, h = page.rect.width, page.rect.height
                    size = min(
                        h * line["h"] * 0.85, w * line["w"] / max(len(line["text"]), 1)
                    )
                    page.insert_text(
                        (w * line["x"], h * (line["y"] + 0.85 * line["h"])),
                        line["text"],
                        fontname="korea",
                        fontsize=size,
                        render_mode=3,
                    )
        if not text:
            raise ValueError("인식할 수 있는 글자가 없습니다.")
        if action == "OCR":
            (dest / "ocr.txt").write_text("\n".join(text))
            return
    elif action in ("워터마크", "쪽 번호"):
        for page in doc:
            page.remove_rotation()
            w, h = page.rect.width, page.rect.height
            if action == "쪽 번호":
                page.insert_text(
                    (w / 2 - 10, h - 15), str(page.number + 1), fontsize=11
                )
            else:
                size = min(44, w * 0.8 / len(value))
                page.insert_textbox(
                    (0, h * 0.45, w, h),
                    value,
                    fontname="korea",
                    fontsize=size,
                    align=1,
                    color=(0.28, 0.36, 0.55),
                    fill_opacity=0.35,
                )
    elif action == "PDF 압축":
        doc.rewrite_images(dpi_threshold=180, dpi_target=150, quality=78)
    else:
        raise ValueError(action)
    doc.save(dest / "edited.pdf", garbage=4, deflate=True, use_objstms=1)


def photo(src, action, value, dest):
    import pillow_heif
    from PIL import Image, ImageOps

    pillow_heif.register_heif_opener()
    if src.suffix.lower() in (".dng", ".arw", ".cr2", ".nef", ".raf", ".rw2"):
        import rawpy

        with rawpy.imread(str(src)) as raw:
            im = Image.fromarray(raw.postprocess(use_camera_wb=True))
    elif src.suffix.lower() == ".svg":
        import pymupdf

        page = pymupdf.open(src)[0]
        pix = page.get_pixmap(alpha=True)
        im = Image.frombytes("RGBA", (pix.width, pix.height), pix.samples)
    else:
        im = ImageOps.exif_transpose(Image.open(src))
    if action == "OCR":
        with tempfile.TemporaryDirectory() as tmp:
            image = Path(tmp) / "input.png"
            im.save(image)
            lines = recognize(image)
        if not lines:
            raise ValueError("글자를 인식하지 못했습니다.")
        (dest / "ocr.txt").write_text("\n".join(line["text"] for line in lines))
        return
    ext = action.lower()
    if action == "크기 조절":
        width = int(value)
        if not 1 <= width <= 16384 or width**2 * im.height / im.width > 100000000:
            raise ValueError("이미지 크기를 확인하세요.")
        im = im.resize(
            (width, max(1, round(width * im.height / im.width))),
            Image.Resampling.LANCZOS,
        )
        ext = "png"
    elif action in ("배경 제거", "AI 확대"):
        import numpy as np
        import onnxruntime as ort

        bg = action == "배경 제거"
        model = ort.InferenceSession(
            str(MODELS / ("u2netp.onnx" if bg else "sr.onnx")),
            providers=["CPUExecutionProvider"],
        )

        def predict(x):
            return model.run(None, {model.get_inputs()[0].name: x.astype("float32")})[
                0
            ][0, 0]

        if bg:
            x = np.asarray(im.convert("RGB").resize((320, 320))) / 255
            x = (x - [0.485, 0.456, 0.406]) / [0.229, 0.224, 0.225]
            mask = predict(x.transpose(2, 0, 1)[None])
            im = im.convert("RGBA")
            im.putalpha(
                Image.fromarray((mask.clip(0, 1) * 255).astype("uint8")).resize(
                    im.size, Image.Resampling.LANCZOS
                )
            )
        else:
            if im.width * im.height > 12000000:
                raise ValueError("먼저 이미지를 1200만 화소 이하로 줄이세요.")
            y, cb, cr = im.convert("YCbCr").split()
            size = (im.width * 3, im.height * 3)
            out = Image.new("L", size)
            padded = np.pad(np.asarray(y), ((8, 232), (8, 232)), mode="edge")
            for top in range(0, y.height, 208):
                for left in range(0, y.width, 208):
                    tile = padded[top : top + 224, left : left + 224]
                    result = predict(tile[None, None] / 255)[24:-24, 24:-24]
                    out.paste(
                        Image.fromarray((result.clip(0, 1) * 255).astype("uint8")),
                        (left * 3, top * 3),
                    )
            im = Image.merge("YCbCr", (out, cb.resize(size), cr.resize(size))).convert(
                "RGB"
            )
        ext = "png"
    elif action == "정보 삭제":
        im.info.clear()
        ext = "png"
    elif action == "사진 압축":
        ext = "jpg"
    if ext in ("bmp", "jpg", "heic", "avif", "pdf"):
        im = im.convert("RGB")
    im.save(dest / f"photo.{ext}", quality=75 if action == "사진 압축" else 90)


def speech(src, action, dest):
    import numpy as np
    from pywhispercpp.model import Model

    audio = execute(
        FF,
        "-v",
        "error",
        "-protocol_whitelist",
        "file",
        "-i",
        src,
        "-ac",
        "1",
        "-ar",
        "16000",
        "-f",
        "f32le",
        "-",
    )
    model = Model(
        str(MODELS / "base.bin"),
        print_progress=False,
        print_realtime=False,
        language="auto",
    )
    segments = model.transcribe(np.frombuffer(audio, dtype=np.float32).copy())
    if not segments:
        raise ValueError("음성을 인식하지 못했습니다.")

    def stamp(t):
        return (
            f"{t // 360000:02}:{t // 6000 % 60:02}:{t // 100 % 60:02},{t % 100 * 10:03}"
        )

    sub = action == "SRT"
    lines = [
        f"{i}\n{stamp(s.t0)} --> {stamp(s.t1)}\n{s.text.strip()}\n"
        if sub
        else s.text.strip()
        for i, s in enumerate(segments, 1)
    ]
    (dest / ("captions.srt" if sub else "speech.txt")).write_text("\n".join(lines))


def language(text, action, value, dest):
    from llama_cpp import Llama, LlamaGrammar

    base = Path.home() / ".ollama/models"
    manifest = json.loads(
        (base / "manifests/registry.ollama.ai/library/qwen3/4b").read_text()
    )
    layer = next(
        item for item in manifest["layers"] if item["mediaType"].endswith(".model")
    )
    model = Llama(
        model_path=str(base / "blobs" / layer["digest"].replace(":", "-")),
        n_ctx=8192,
        n_gpu_layers=-1,
        verbose=False,
    )
    instruction = (
        "다음 문서의 핵심을 한국어로 간결하게 요약하세요."
        if action == "요약"
        else f"Translate the following text into {value}. Return only the translation."
    )
    if not text.strip():
        raise ValueError("본문이 비어 있습니다.")
    grammar = LlamaGrammar.from_json_schema(
        '{"type":"object","properties":{"result":{"type":"string"}},"required":["result"],"additionalProperties":false}',
        verbose=False,
    )
    chunks = []
    for start in range(0, len(text), 1400):
        prompt = (
            "<|im_start|>system\n"
            + instruction
            + ' Reply with just the result in JSON as {"result":"..."}.<|im_end|>\n<|im_start|>user\n'
        )
        tokens = model.tokenize(prompt.encode(), special=True)
        tokens += model.tokenize(
            text[start : start + 1400].encode(), add_bos=False, special=False
        )
        tokens += model.tokenize(
            b" /no_think<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n",
            add_bos=False,
            special=True,
        )
        choice = model(tokens, max_tokens=3600, temperature=0.4, grammar=grammar)[
            "choices"
        ][0]
        if choice["finish_reason"] == "length":
            raise ValueError("모델이 답변을 완료하지 못했습니다.")
        output = json.loads(choice["text"])["result"].strip()
        if not output:
            raise ValueError("빈 응답입니다.")
        chunks.append(output)
    (dest / "result.txt").write_text("\n\n".join(chunks))


def media(files, action, value, dest):
    args = [FF, "-v", "error", "-nostdin"]
    for f in files:
        args += ["-protocol_whitelist", "file", "-i", f]
    ext = action.lower()
    if action == "이어 붙이기":
        tracks = []
        for i, f in enumerate(files):
            probe = execute(
                FF.with_name("ffprobe"),
                "-v",
                "error",
                "-protocol_whitelist",
                "file",
                "-show_entries",
                "stream=codec_type",
                "-of",
                "csv=p=0",
                f,
            )
            tracks.append(b"audio" in probe)
        if len(set(tracks)) > 1:
            raise ValueError("오디오 유무가 같은 영상을 선택하세요.")
        filters = []
        inputs = ""
        for i in range(len(files)):
            filters.append(
                f"[{i}:V:0]scale=1280:720:force_original_aspect_ratio=decrease,pad=1280:720:(ow-iw)/2:(oh-ih)/2,setsar=1,fps=30,setpts=PTS-STARTPTS[v{i}]"
            )
            inputs += f"[v{i}]"
            if tracks[i]:
                filters.append(
                    f"[{i}:a]aresample=48000,aformat=channel_layouts=stereo,asetpts=PTS-STARTPTS[a{i}]"
                )
                inputs += f"[a{i}]"
        filters.append(inputs + f"concat=n={len(files)}:v=1:a={int(tracks[0])}")
        args += ["-filter_complex", ";".join(filters)]
        ext = "mp4"
    elif action == "GIF":
        args += [
            "-an",
            "-vf",
            "fps=12,scale='min(640,iw)':-1,split[a][b];[a]palettegen[p];[b][p]paletteuse",
        ]
    elif action in ("AAC", "OGG", "OPUS"):
        args += ["-vn", "-c:a", "aac" if action == "AAC" else "libopus"]
    elif action == "WEBM":
        args += ["-c:v", "libvpx-vp9", "-c:a", "libopus"]
    elif action == "AVI":
        args += ["-c:v", "mpeg4", "-c:a", "libmp3lame"]
    elif action in ("영상 자르기", "음원 자르기"):
        start, end = map(float, value.split("-"))
        if not 0 <= start < end:
            raise ValueError("시간 범위를 확인하세요.")
        args += ["-ss", str(start), "-t", str(end - start)]
        ext = "mp4" if action.startswith("영상") else "m4a"
        if ext == "m4a":
            args += ["-vn"]
    elif action in ("720p", "1080p", "영상 압축"):
        ext = "mp4"
        args += [
            "-c:v",
            "libx264",
            "-crf",
            "29" if action == "영상 압축" else "22",
            "-c:a",
            "aac",
        ]
        if action.endswith("p"):
            args += ["-vf", f"scale=-2:'min(ih,{action[:-1]})'"]
    execute(*args, dest / f"media.{ext}")


def office(src, action, dest):
    ext = src.suffix.lower()
    target = action.lower()
    if target in ("xlsx", "csv") and ext in (".csv", ".xlsx"):
        import csv

        from openpyxl import Workbook, load_workbook

        if target == "xlsx":
            book = Workbook()
            with src.open(encoding="utf-8-sig", newline="") as file:
                for n, row in enumerate(csv.reader(file), 1):
                    for i, text in enumerate(row, 1):
                        book.active.cell(n, i, text).data_type = "s"
            book.save(dest / "sheet.xlsx")
        else:
            book = load_workbook(src, read_only=True, data_only=True)
            for i, sheet in enumerate(book, 1):
                with (dest / f"sheet-{i}.csv").open(
                    "w", encoding="utf-8-sig", newline=""
                ) as file:
                    csv.writer(file).writerows(sheet.values)
        return
    if "epub" in (target, ext[1:]) or (ext, target) in [
        (".md", "docx"),
        (".docx", "md"),
    ]:
        import pypandoc

        execute(
            pypandoc.get_pandoc_path(),
            "--sandbox",
            *(["-f", "markdown"] if ext == ".txt" else []),
            src,
            "-t",
            "plain" if target == "txt" else "markdown" if target == "md" else target,
            "-o",
            dest / f"book.{target}",
        )
        return
    tool = next(
        (
            root / "LibreOffice.app/Contents/MacOS/soffice"
            for root in [ROOT, Path("/Applications")]
            if (root / "LibreOffice.app").exists()
        ),
        None,
    )
    with tempfile.TemporaryDirectory() as tmp:
        fmt = "pdf" if target == "png" else target
        execute(
            tool,
            "-env:UserInstallation=" + Path(tmp).as_uri(),
            "--headless",
            "--convert-to",
            fmt,
            "--outdir",
            dest,
            src,
        )
        if not list(dest.iterdir()):
            raise ValueError("오피스 문서를 내보낼 수 없습니다.")
        if target == "png":
            slides(next(dest.iterdir()), dest)


def slides(src, dest):
    import pymupdf

    with pymupdf.open(src) as doc:
        for page in doc:
            page.get_pixmap(dpi=144).save(str(dest / f"slide-{page.number + 1}.png"))
    src.unlink()


def main():
    req = json.load(sys.stdin)
    files = list(map(Path, req["files"]))
    dest = Path(req["dest"])
    kind, action, value = req["kind"], req["action"], req["value"]
    if action in ("암호 설정", "워터마크", "번역") and not value.strip():
        raise ValueError("값을 입력하세요.")
    if kind == "media":
        media(files, action, value, dest)
    elif kind == "ai":
        language(req["text"], action, value, dest)
    elif kind == "pdf":
        pdf_job(files[0], action, value, dest)
    elif kind == "photo":
        photo(files[0], action, value, dest)
    elif kind == "speech":
        speech(files[0], action, dest)
    elif kind == "slides":
        slides(dest / "slides.pdf", dest)
    elif kind == "office":
        office(files[0], action, dest)
    else:
        raise ValueError(kind)


if __name__ == "__main__":
    try:
        main()
    except subprocess.CalledProcessError as error:
        print(error.stderr.decode(errors="replace")[-800:] or str(error.returncode))
        sys.exit(1)
    except (ValueError, OSError, RuntimeError) as error:
        print(str(error))
        sys.exit(1)
