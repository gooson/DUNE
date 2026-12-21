# DUNE 1.3.0 App Store ASO

미국 영어 상품 페이지의 검색어와 앱 소개를 갱신했다. [메타데이터](metadata.json)는 App Store Connect에 저장한 값이다.

| 항목 | 값 |
|---|---|
| 제목 | DUNE: Readiness & Gym Log |
| 부제 | Workout, Sleep & Recovery |
| 검색어 | 100자 |
| 프로모션 문구 | 121자 |
| 설명 | 1,311자 |

[App Store Connect의 iOS 초안](https://appstoreconnect.apple.com/apps/6759668686/distribution/ios/version/inflight)을 `PREPARE_FOR_SUBMISSION`으로 생성했다. `en-US`의 다섯 필드를 API로 저장하고 재조회하여 정확히 일치하는 것을 확인했다. 다른 다섯 로케일의 메타데이터와 배포 중인 1.2.0의 앱 정보·버전 메타데이터도 대조했다. 모두 기존 값과 일치했다.

운동 이후 Apple 시스템 평점 요청을 별도 기능으로 구현했다. 시스템 평가 요청은 별도 새로운 기능 마케팅 공지 대상에서 제외한다. iPhone, iPad, Duo 접힘·펼침에서 실제 표시·닫기와 동일 버전 재요청 제한을 검증하고 캡처를 [디자인맵](../../design/phone-design-map/actual/workout-rating-2026-12-21/index.html)에 등록했다. 1.3.0의 바이너리 연결 및 심사 제출은 이후 진행한다.

운동 외 Today의 컨디션 상세, Life의 습관 빠른 기록, Wellness의 지난밤 수면 상세에서도 조건 충족 후 시스템 평점 요청을 지원한다. 설정의 앱 정보에서 직접 평가 메뉴를 사용할 수 있다. 평점 요청 확대는 새 기능 홍보 대상에서 제외한다. [실제 네 기기 상태의 검증 캡처](../../design/phone-design-map/actual/rating-expansion-2026-12-21/index.html).

## 1.3.0 새로운 기능 스토어 문구

[새 소식 초안](whats-new.json)의 `localizations`에는 한국어(ko), 미국 영어(en-US), 일본어(ja), 스페인어(es-ES), 간체 중국어(zh-Hans), 번체 중국어(zh-Hant) 문구를 준비했다. 각 `whatsNew` 값은 해당 언어의 App Store 버전 업데이트 설명으로 사용할 수 있다. 1.2.0 공지 병합 `b9620348a` 이후 `cbc8efcc6`까지의 공지 대상을 검토했다. 스토어 초안은 저장소 내 작성본이며 App Store Connect 저장 및 재조회가 남아 있다. 기존 `metadata.json`은 위 ASO 저장 시점의 메타데이터 근거로 보존한다.

| 공지 주제 | 사용 경로 및 조건 | 구현·검증 근거 |
| --- | --- | --- |
| 통합 배지 컬렉션 | Today·Activity·Wellness·Life의 배지 컬렉션에서 전체 배지 도감, 종목별 컬렉션과 달성 조건을 확인한다. 검색과 필터는 영역·획득 상태·기간에 따라 시리즈를 보여준다. 확인 가능한 과거 기록으로 획득일과 현재 최고 기록을 복원하며 근거가 부족한 항목은 대기 상태를 유지한다. | [통합 컬렉션](../../solutions/architecture/2026-12-21-unified-badge-collection-and-sharing.md), [배지 도감](../../solutions/architecture/2026-12-22-badge-universe-record-recovery.md), [검색·필터 개선](../../solutions/general/2026-12-22-badge-collection-filter-sheet.md) |
| 운동 메달과 공유 | 배지 컬렉션에서 획득 배지를 골라 공유 이미지를 만든다. 전체 배지 도감의 상세에서는 수치 포함 여부를 선택하며 피드·스토리 미리보기를 확인할 수 있다. | [메달 디자인과 기록](../../solutions/architecture/2026-12-21-astra-workout-medals.md), [공유 선택 검증](../../solutions/architecture/2026-12-22-badge-universe-record-recovery.md) |
| 연도별 세계·국가 시즌 미션 | 배지 컬렉션의 기념일에서 연도와 세계·국가를 탐색한다. 미션이 요구하는 운동 또는 HealthKit 기록이 해당 기간에 확인되면 연도별 배지를 획득한다. Watch에는 동기화된 현재 미션과 운동 시작 경로가 표시된다. | [시즌 미션](../../solutions/architecture/2026-12-20-seasonal-mission-calendar-and-immutable-awards.md) |
| 인바디 가져오기 | Wellness → 신체 기록 → 인바디 결과 가져오기에서 스캔, 사진, PDF, 인바디 CSV, 직접 입력을 지원한다. CSV는 여러 날짜를 검토·선택할 수 있으며 저장 대상과 기존 기록 갱신 여부를 확인한다. 카메라 스캔은 지원 기기에 한하며 지원되는 건강 앱 지표 쓰기는 별도 선택 사항이다. | [인바디 보고서 가져오기](../../solutions/architecture/2026-12-19-inbody-report-import-unified-history.md), [CSV 입력 검증](../../solutions/testing/2026-12-21-inbody-csv-import-and-localization.md) |
| 통합 신체 기록·시각적 검사 상세 | Wellness → 신체 변화 → 신체 기록에서 기록·지표 탭, 기간·출처 별 추이를 확인한다. 인바디 결과에는 제공된 기준 범위, 부위별 수치, 인체도 등을 표시한다. 같은 측정의 중복을 정리하고 별도 측정은 보존한다. | [통합 신체 기록](../../solutions/architecture/2026-12-21-inbody-source-aware-metric-history.md) |
| 운동 세트 자세 분석 및 리플레이 | Wellness → 추가 → 실시간 분석 → 세트 녹화 또는 앨범에서 시작한다. 지원 운동, 영상 속 관절 확인 여부에 따라 분석 항목이 달라진다. 분석을 저장할 수 있으며 영상 보관은 선택 사항이다. | [운동 폼 코치](../../solutions/architecture/2026-12-21-exercise-form-coach.md) |
| 한국어 러닝 안내 목소리 | 설정 → 운동 설정 → 안내 목소리에서 네 가지 AI 제작 한국어 음성의 선택·미리듣기를 제공한다. 실제 최종 iPhone 선택 화면과 고지가 확인됐다. | [최종 iPhone 화면](../../design/phone-design-map/actual/whats-new-1.3.0/source/iphone-guidance-voice.png), [기존 음원 검증 범위](../../solutions/architecture/2026-12-21-supertonic-running-voice.md) |

## 공개 검수 대기 후보

아래 기능의 한국어·영어·일본어 및 스페인어·간체·번체 중국어 후보 문구는 `whats-new.json`의 `candidates`에 있다.

- Game Center 운동 리그. 게임 센터 설정과 실계정 검증, 정식 점수 게시 가능 상태 및 공개 심사가 완료된 후 공지한다. 현재 정식 배포의 `DUNEGameCenterCompetitionPublishingEnabled=false`이며 검증된 TestFlight 설치에서만 테스트 게시를 활성화하는 별도 설정을 사용한다. 실제 두 계정 간 경쟁과 점수 제출 검증이 남아 있다. [운동 리그 출시 설정 및 확인](../game-center-competition-release.md).

스토어 문구의 공개 검수에는 대상 빌드에서 확인한 시작 경로와 결과, 공개 가능한 실제 앱 이미지가 필요하다. 운동 자세 분석의 실제 카메라 관절 인식 및 바벨 추적 정확도는 별도 확인 대상이며, 준비된 문구는 지원 운동과 영상에 따라 확인할 수 있는 분석 기능을 안내한다. 기존 검증 기록의 범위는 위 링크에 명시되어 있다.
