---
tags: [exercise, machine, search, aliases, watchos, workout-symbols]
date: 2027-01-02
category: solution
status: implemented
---

# 웨이트 머신 운동과 별칭 검색

## 문제

프리처 컬은 바벨과 EZ바 두 가지로만 등록돼 있었다. 상완 패드와 레버가 있는 이두 머신을 암컬로 찾을 수 없었다. 띄어쓰기와 붙임표에 따라 결과가 달랐고 설정과 운동 선택, Watch에서 초성과 별칭이 서로 다르게 처리됐다.

## 해결

내장 운동 133개의 ID와 입력 방식을 보존하고 40개를 추가했다. 기존 37개와 신규 40개에 영문, 한글 표기 차이, 현장 명칭 등을 포함해 별칭 595개를 더했다. JSON은 173행이며 기존 변형 운동은 계속 대표 운동으로 합친다. 같은 장비의 판매명은 별칭에 넣고, 운동 경로·장비가 달라 기록을 분리할 필요가 있을 때 별도 ID를 사용한다. 제조사별 보급률 조사나 기종 판별 기능은 포함하지 않는다.

| 분류 | 신규 기록 항목 | 비교 자료 |
|---|---|---|
| 팔 3 | 프리처 컬 머신, 트라이셉스 익스텐션 머신, 시티드 딥 머신 | [디랙스 암 컬](https://www.draxfit.com/en/strength/welliv-pro-arm-curl), [Precor 이두·삼두 겸용](https://www.precor.com/en-US/products/VSL025BP), [Hammer Strength 시티드 딥](https://www.lifefitness.com/en-us/catalog/strength-training/plate-loaded/plate-loaded-seated-dip) |
| 등 7 | 시티드 로우, 하이 로우, 로우 로우, 가슴 지지 티바 로우, DY 로우, 풀오버, 프론트 랫 풀다운 | [실제 국내 기구 목록](https://bienfit.kr/facilities/equipment/), [FIBO 2026](https://www.lifefitness.com/en-eu/about/newsroom/future-performance-fibo-2026), [DY 로우](https://www.lifefitness.com/en-us/catalog/strength-training/plate-loaded/plate-loaded-iso-lateral-d-y-row), [풀오버](https://www.lifefitness.com/en-us/catalog/strength-training/plate-loaded/plate-loaded-pullover) |
| 어깨·가슴 5 | 레터럴 레이즈, 슈러그, 디클라인 펙 플라이, 디클라인 체스트 프레스, 와이드 체스트 프레스 | [Matrix HFA 2026](https://us.matrixfitness.com/eng/about-us/press-releases/matrix-fitness-to-preview-new-innovations), [슈러그](https://www.lifefitness.com/en-us/catalog/strength-training/plate-loaded/plate-loaded-seated-standing-shrug), [와이드 체스트](https://www.lifefitness.com/en-us/catalog/strength-training/plate-loaded/plate-loaded-iso-lateral-wide-chest) |
| 몸통 3 | 복근 크런치, 백 익스텐션, 토르소 로테이션 | [Life Fitness Insignia](https://www.lifefitness.com/en-us/catalog/strength-training/selectorized/insignia-series) |
| 하체 10 | 펜듈럼·벨트·브이 스쿼트, 스쿼트 프레스, 버티컬·시티드 레그 프레스, 닐링·스탠딩 레그 컬, 시티드 카프 레이즈, 런지 머신 | [펜듈럼](https://www.lifefitness.com/en-us/catalog/strength-training/plate-loaded/pendulum-x-squat), [슈퍼 스쿼트 프레스](https://www.lifefitness.com/en-us/catalog/strength-training/plate-loaded/super-squat-press), [수직 레그 프레스](https://www.panattasport.com/en/free-weight-special/super-vertical-leg-press/), [런지](https://www.panattasport.com/en/free-weight-special/super-lunge-machine/) |
| 둔근·후면 6 | 힙 쓰러스트, 글루트 킥백, 스탠딩 힙 어브덕션, 글루트 프레스, 리버스 하이퍼 익스텐션, 글루트 햄 레이즈 | [글루트 드라이브](https://www.lifefitness.com/en-us/catalog/strength-training/plate-loaded/hammer-strength-plate-loaded-glute-drive), [멀티 앵글 글루트 프레스](https://bootybuilder.com/product/booty-builder-multi-angle-glute-press/), [Rogue GHD와 리버스 하이퍼](https://www.roguefitness.com/rogue-donkey) |
| 보조 2 | 어시스트 풀업, 어시스트 딥스 | [Assist Dip Chin](https://www.lifefitness.com/en-us/catalog/strength-training/selectorized/insignia-series-assist-dip-chin) |
| 스미스 4 | 벤치프레스, 숄더 프레스, 힙 쓰러스트, 런지 | 기존 스미스 머신·바벨 운동의 기록 분리 기준 적용 |

기본 목록은 [exercises.json](../../../DUNE/Data/Resources/exercises.json), 화면별 심볼은 [WorkoutSymbolCatalog](../../../DUNE/Presentation/Shared/Extensions/WorkoutSymbolCatalog.swift)에 있다. 31종을 공용 벡터로 추가하고 9개는 동작이 같은 기존 심볼을 쓴다. 프론트 랫 풀다운의 시스템 심볼에는 구형 OS용 그림이 있다.

- 라이브러리 로드 시 이름별 검색 키를 만든다. 공백·기호·대소문자를 정리하고 한글 초성과 단어 순서를 비교한다. 짧은 단어를 분리하면 암 컬에 싱글 암 바벨 컬까지 섞이므로 한 글자가 포함된 검색은 이어진 이름을 우선한다.
- 전체 머신 필터는 케이블과 전용 머신까지 포함한다. 특정 머신을 고르면 범용 머신이 섞이지 않는다. 기존 AI 추천 장비 호환 정책은 유지했다.
- Watch는 표시명 외에 영문명과 별칭도 받는다. 펙덱 아이소메트릭 홀드처럼 대표 운동으로 합치는 항목의 한글명과 영문명도 전송본에서 확인한다. 같은 ID로 이름만 바뀔 때도 수신한 목록의 변경 횟수를 보고 다시 검색한다. 지원 중량이 추가 하중으로 집계되지 않도록 어시스트 운동은 세트·횟수를 사용한다. 보조 kg 전용 기록과 통계는 제공하지 않는다.
- 동작별 MET는 기존 근력 운동의 추정값을 적용했다. 모델별 열량을 측정한 값은 아니다.

## 검색 예시

| 입력 | 기대 결과 |
|---|---|
| 암컬, ArmCurl, 프리쳐컬머신, ㅍㄹㅊㅋㅁㅅ | 프리처 컬 머신 1개 |
| 프리처 컬 | 바벨, EZ바, 머신 3개 |
| 롱풀 | 시티드 케이블 로우 |
| 사레레머신 | 레터럴 레이즈 머신 |
| 어시스트 친딥 | 어시스트 풀업과 어시스트 딥스 |
| 이너타이, 아웃타이 | 각각 힙 어덕션, 힙 어브덕션 |

iPad의 빠른 시작 목록에서 456pt 너비의 행 중앙을 눌렀을 때 운동이 선택되지 않았다. 운동 이름보다 넓은 영역까지 버튼 라벨이 차지하도록 너비와 터치 영역 설정을 라벨 안으로 옮겼다. 별도 정보 버튼은 그대로 뒀다.

## 재발 방지

- ExerciseDefinitionTests에서 원본 이름과 별칭 전체를 검색하고 각 대표 ID가 한 번만 나오는지 확인한다. 40개 머신은 한글·영어 머신 검색과 명시적인 아이콘 연결을 검증한다.
- WorkoutSymbolCatalogTests에서 모든 ID와 실제 이미지, OS별 대체 심볼을 확인한다. WatchExerciseLibraryPayloadBuilderTests와 WatchExerciseHelpersTests는 이름 전송, 초성, 기구·분류 조합을 검증한다.
- ActivityExercisePickerRegressionTests와 WatchWorkoutFlowSmokeTests에서 검색 결과 선택과 다음 화면을 확인한다. Watch UI 검증은 테스트용 목록을 이용하며 실제 계정 동기화는 별도다.

## 확인 결과

- 내장 운동별로 한글명, 영문명, 별칭을 중복 제거한 1,761건을 대조했다. 모두 기대한 대표 운동이 각각 한 번씩 나왔다. iOS 검색·전송 테스트 34개, 아이콘 테스트 5개, Watch 운동 도우미 테스트 39개가 통과했다. iOS와 watchOS 빌드에 공용 운동 아이콘 139개가 모두 포함됐다.
- [실제 화면과 검증 출처](../../design/phone-design-map/actual/machine-exercises-2027-01-02/index.html)에서 기기별 검색 결과를 확인할 수 있다. Watch는 테스트 목록과 검색어를 미리 넣고 결과를 눌러 확인했다. 실기기 간 동기화나 키보드 입력은 검증하지 않았다.

기능 공지 후보로 분류한다. 활동 탭에서 추가 버튼을 누르고 암컬 또는 프리쳐컬을 검색해 프리처 컬 머신을 선택하면 된다.
