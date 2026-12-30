set -eu
envdir="$HOME/Library/Application Support/FileShift/documents"
if [ ! -x "$envdir/bin/python" ]; then
  uv venv --python 3.12 "$envdir"
fi
uv pip install --python "$envdir/bin/python" python-hwpx==7.4.0
