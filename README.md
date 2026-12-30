# FileShift

macOS용 로컬 파일 변환기. Xcode가 설치된 Mac에서 `sh build.sh`를 실행하고 `.build/FileShift.app`을 연다. 영상과 음원은 Homebrew 경로의 FFmpeg와 ffprobe를 사용한다.

최초 설정 시 uv와 Homebrew FFmpeg를 설치하고 `sh setup-offline.sh`를 실행한다. Python 의존성, Whisper Base, U²-NetP, 초해상도 모델을 내려받는다. LibreOffice는 /Applications 또는 ~/Library/Application Support/FileShift에 설치한다. 요약·번역은 Ollama의 로컬 qwen3:4b GGUF를 직접 읽는다. 모델이 없다면 설정할 때만 `ollama pull qwen3:4b`가 필요하다. 변환 중 서버는 필요 없다. Pages, Keynote, Numbers는 각 앱과 자동화 권한이 필요하다.

1. Finder 또는 바탕화면에서 파일을 선택하고 **⌃⌥Space**를 누른다. 첫 실행 시 Finder 자동화 권한이 필요할 수 있다. 창에서 직접 파일을 선택해도 된다.
2. 커서 주변에 나타나는 원형 메뉴에서 원하는 조각을 클릭한다. 작업이 많을 때는 **다음**으로 넘긴다. 마지막 페이지에서 다시 누르면 첫 페이지로 돌아온다. 검색은 모든 페이지에 적용된다. 단축키를 누른 채 조각 위로 이동한 뒤 키를 떼도 실행된다. 이동 없이 키만 떼면 메뉴가 유지된다. 화면 가장자리에서는 메뉴가 화면 안쪽으로 이동한다.
3. 가운데 파일 아이콘이나 이름을 드래그하면 메뉴가 이동하고, 클릭하면 파일을 다시 선택한다. 슬라이더 버튼으로 검색, JPG 품질, 병합 순서를 조정한다. ↑↓와 Return으로도 작업을 실행할 수 있다.
4. 완료되면 메뉴가 닫힌다. 결과는 각 원본 폴더에 저장하고 병합 결과는 첫 번째 파일의 폴더에 저장한다. 이름이 겹치면 번호를 붙인다.
5. Esc 또는 바깥 클릭으로 메뉴를 닫는다. 메뉴 막대의 순환 화살표에서 다시 열거나 단축키를 변경하거나 종료한다.

| 입력 | 작업 |
| --- | --- |
| PDF | 병합, 페이지별 PDF·PNG·JPG, 본문을 DOCX·HWP·HWPX·ODT·RTF·TXT·HTML로 저장 |
| HWP 5.0, HWPX, DOC, DOCX, RTF, ODT, TXT, MD | PDF, HWP, HWPX, DOC, DOCX, RTF, ODT, TXT, MD, HTML |
| 스캔 PDF, 이미지 | 한글·영어 OCR → TXT, PDF는 검색 가능한 PDF로 저장 |
| PDF 편집 | 쪽 선택·순서 변경, 삭제, 번호, 워터마크, 암호 설정, 압축, 내장 그림, 표 → XLSX, 서식 Word |
| XLSX, CSV, XLS, ODS | XLSX, CSV, PDF, ODS. XLSX → CSV는 시트마다 파일 생성 |
| PPT, PPTX, ODP | PDF, 슬라이드별 PNG, PPTX, ODP |
| Pages, Keynote, Numbers | 각각 DOCX, PPTX, XLSX 및 PDF. Keynote는 PNG도 지원 |
| EPUB | DOCX, TXT, MD, HTML. DOCX·MD·ODT·TXT에서 EPUB 생성 |
| PDF, 한글, Word, 텍스트 문서 | 본문 요약·번역 → TXT |
| 일반 이미지, SVG, RAW 일부 | PNG, JPG, TIFF, PDF, WEBP, HEIC, AVIF, GIF, BMP, 크기 조절, 사진 압축, 정보 삭제, 배경 제거, AI 3배 확대. 일반 이미지 여러 장은 한 PDF로 묶기 가능 |
| MOV, MP4, MKV, AVI, WebM 등 | MOV, MP4, WebM, MKV, AVI, GIF, 압축, 720p·1080p 제한, 구간 자르기, 이어 붙이기 |
| 음원 및 오디오 포함 영상 | MP3, WAV, FLAC, M4A, OPUS, OGG, AAC, 음원 자르기, 받아쓰기, SRT 자막 |

## 사용 시 참고

- 동일한 확장자는 일반 변환에서 제외한다. 여러 파일은 공통 작업만 표시한다. 원본은 유지되며 일괄 처리 중 오류가 발생하면 이미 나온 결과는 남는다.
- PDF의 **DOCX**는 본문만 옮긴다. **서식 Word**는 표와 배치를 추정한다. 스캔은 먼저 **검색 PDF**로 변환한다. OCR은 기존 텍스트가 없는 페이지에 적용한다. 표 추출은 선이 뚜렷한 표에 적합하다. 쪽 선택에 `3,1-2`를 입력하면 3, 1, 2 순서로 저장한다.
- HWP 5.0 이전 형식은 미지원이다. 한글과 다른 문서 간 변환은 본문 중심이다. 서식·폰트·이미지·애니메이션이 달라질 수 있다. 압축 후 크기가 더 커질 수도 있다.
- 영상 이어 붙이기는 오디오 유무가 같은 영상을 720p 30fps로 정규화한다. 구간은 초 단위로 입력한다. RAW는 DNG, ARW, CR2, NEF, RAF, RW2 중 LibRaw가 지원하는 카메라에 한한다.
- AI 결과는 검토가 필요하다. 긴 문서의 번역·요약은 1,400자씩 처리한다. 이미지 확대는 1,200만 화소 이하 입력을 지원한다. 대용량 작업은 메모리와 시간이 많이 필요하다.
