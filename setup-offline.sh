set -eu
sh setup-docs.sh
root="$HOME/Library/Application Support/FileShift"
mkdir -p "$root/models"
uv pip install --python "$root/documents/bin/python" pymupdf==2.3 pdf2docx==0.5.13 pillow==13.0.0 pillow-heif==1.9.0 rawpy==0.28.0 openpyxl==3.1.5 python-pptx==1.0.2 pypandoc-binary==1.17 onnxruntime==1.32.0 pywhispercpp==1.5.3 llama-cpp-python==0.3.38
model() {
  file="$root/models/$1"
  if [ ! -f "$file" ]; then
    curl -fsSL --retry 2 "$2" -o "$file.part"
    echo "$3  $file.part" | shasum -a 256 -c -
    mv "$file.part" "$file"
  fi
  echo "$3  $file" | shasum -a 256 -c -
}
model base.bin https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base.bin 60ed5bc3dd14eea856493d334349b405782ddcaf0028d4b5df4088345fba2efe
model u2netp.onnx https://github.com/danielgatis/rembg/releases/download/v0.0.0/u2netp.onnx 309c8469258dda742793dce0ebea8e6dd393174f89934733ecc8b14c76f4ddd8
model sr.onnx https://media.githubusercontent.com/media/onnx/models/main/validated/vision/super_resolution/sub_pixel_cnn_2016/model/super-resolution-10.onnx 85f36ff88cc504a24af5e0602148bc56a8aa09a58eca8c0da2756f3e8186035e
