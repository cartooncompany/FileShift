# FileShift

macOS용 로컬 파일 변환기. Xcode가 설치된 Mac에서 `sh build.sh`를 실행하고 `.build/FileShift.app`을 연다. 영상과 음원은 Homebrew 경로의 FFmpeg와 ffprobe를 사용한다.

1. Finder 또는 바탕화면에서 파일을 선택하고 **⌃⌥Space**를 누른다. 첫 실행 시 Finder 자동화 권한이 필요할 수 있다. 창에서 직접 파일을 선택해도 된다.
2. 작업을 검색하고 ↑↓로 선택한 뒤 Return을 누른다. 작업을 클릭하면 즉시 실행된다. JPG 품질은 방향키로 JPG를 선택한 뒤 조절한다.
3. PDF 여러 개를 선택하면 목록의 ↑ 버튼으로 순서를 바꾸고 병합할 수 있다. 결과는 첫 번째 파일의 폴더에 저장된다. 개별 변환은 각 원본 폴더에 저장하며 이름이 겹치면 번호를 붙인다.
4. Esc로 창을 숨긴다. 메뉴 막대의 순환 화살표에서 다시 열거나 단축키를 변경하거나 종료한다.

| 입력 | 작업 |
| --- | --- |
| PDF | 병합, 페이지별 PDF·PNG·JPG, 텍스트 추출 |
| HWPX | 본문 TXT 추출 |
| DOCX, RTF, ODT, TXT, MD | TXT, RTF, DOCX 변환 |
| macOS가 읽는 일반 이미지 | PNG, JPG, TIFF, PDF, 여러 이미지를 한 PDF로 저장 |
| MOV, MP4, MKV, AVI, WebM 등 | MOV, MP4, 음원 추출 |
| MP3, WAV, FLAC, M4A, AAC 등 | MP3, WAV, FLAC, M4A |

동일한 확장자는 제외한다. 여러 파일은 공통 작업만 표시한다. 구형 HWP와 OCR은 지원하지 않는다. 문서 서식, 애니메이션, 메타데이터는 보존되지 않을 수 있다. 일괄 처리 도중 오류가 나면 앞서 저장한 결과는 남는다.
