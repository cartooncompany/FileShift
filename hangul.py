import io
import sys
from hwpx import HwpxDocument

source, target = sys.argv[1:]
if source == "-":
    doc = HwpxDocument.new()
    for line in sys.stdin.buffer.read().decode("utf-8").splitlines():
        doc.add_paragraph(line)
else:
    doc = HwpxDocument.open(source)

buffer = io.BytesIO()
doc.save(buffer, format=target)
sys.stdout.buffer.write(buffer.getvalue())
