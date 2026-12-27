---
tags: [design, layout, ios, ipados, duo]
date: 2026-10-17
category: plan
status: in-progress
---

# DUNE 레이아웃 맵

2026-12-27 [운동 중 실내외 전환](cardio-environment-switch-proposal.html)은 iPhone과 Watch에서 달리기·걷기를 예로 든 Astra 조작형 시안이다. 달리기는 Watch에서 좌우 스와이프로 기존 시간·거리 화면을 오가며 어느 화면에서든 전환 후 같은 페이지에 머문다. [시작 화면](cardio-start-w23.html)에서 두 환경을 선택할 수 있는 운동에만 전환을 제공한다. [운동 중](cardio-session-w24.html) 전환을 확정하는 순간 이전 구간을 닫고 누적 시간과 거리를 이어 간다. 실내 걷기·달리기의 [경사도](treadmill-incline.html)는 해당 구간에만 적용하고, 실외로 돌아가면 이전 경로와 잇지 않고 새 경로를 그린다. [운동 요약](cardio-summary-w25.html)에서 한 운동의 합계와 구간별 기록을 함께 확인한다. 수치와 경로는 예시이며 앱 구현 전 시안이다.

[A01 활동 링 연결](../phone-design-map/actual/activity-ring-connection-2026-12-27/index.html)은 [테마별 다이얼](../theme-map/themes/activity-rings.html?view=compare)을 미리보기로 보여준다. 요청 전에는 건강 앱 연결과 나중에를, 빈 조회에는 건강 앱의 활동 읽기 경로와 재확인을 제공한다. 접은 안내는 한 줄로 다시 열 수 있다. 오늘만 비어 있으면 최근 7일을 유지한다. 하단 배지 링크는 모든 상태에서 접근할 수 있다.

[활동 링과 배지 실제 화면](../phone-design-map/actual/activity-rings-2026-12-26/index.html)에서 A01·A31·A32·L37의 배치와 기기별 상태를 확인할 수 있다. 활동 링 배지에서는 획득일 기록으로 이동하고 미획득 배지에서는 오늘 달력으로 이동한다.

2026-12-26 [활동 링과 배지](activity-rings-proposal.html)는 A01 성취 기록 아래에 오늘의 링과 최근 7일을 배치한 Astra 시안이다. 월력에서 선택한 날의 목표와 실적을 확인하고, 배지 도감의 활동·운동 습관에서 획득일로 돌아갈 수 있다. 예시 기록으로 누적·연속 달성, 일부 기록과 기록 없음, [12개 테마의 라이트·다크](../theme-map/themes/activity-rings.html?view=compare)를 비교한다.

2026-12-26 [H22 기간별 신체 변화](inbody-trends-proposal.html)는 현재 Body Trends 구성과 기간 선택안을 같은 합성 기록으로 비교하는 Astra 조작형 시안이다. 첫 화면은 최근 측정이 있는 달로 열고 일·주·월·6개월·년·전체를 전환한다. 6개월은 주별 평균, 연간과 전체는 월별 평균을 표시한다. 상단 최근값과 하단 결과 목록은 선택 기간의 개별 측정으로 유지한다. 한 건·빈 기간과 이전·다음 이동을 포함한다. 앱 반영 전 시안이다.

2026-12-26 T03 회복 & 수면의 [실제 화면](../phone-design-map/actual/today-recovery-sleep-2026-12-26/index.html)에서 지난밤 지표 선택과 28일 추세, 두 상세 경로와 공유를 확인했다. [오늘 상태 계약](today-case-matrix.md)과 [수면 상세 및 계획](night-sleep-flow-h17-h18.md)에 기록 기준을 반영했다.

2026-12-26 [마지막 수면 기록의 실제 화면](../phone-design-map/actual/latest-recorded-sleep-2026-12-26/index.html)에서 오늘 기록이 없을 때 T03 카드와 H17 상세가 같은 날짜를 사용하는지 iPhone, iPad, Duo 접힘·펼침에서 확인했다. Duo 접힘은 수면 요약 아래의 상세와 공유 버튼을 직접 눌러 확인했다.

2026-12-25 [오늘의 회복 & 수면 시안](today-recovery-sleep-proposal.html)은 T03 카드에서 지난 수면과 수면 부채, 수면 중 활력 징후와 수면 시간 추세를 함께 읽는 흐름을 제안한다. 기존 수면 지표 상세와 [H17 지난밤 수면](night-sleep-flow-h17-h18.md) 진입을 구분한다. 예시 데이터를 사용한 구현 전 시안이다.

2026-12-24 [기간별 기록 공유 시안](period-share.html)은 기록 카드 하단 공유 버튼과 A(기록 전체)·B(그래프 중심), 피드·스토리, 라이트·다크 및 출처·QR 선택을 연결한다. 화면의 선택 기간과 실제 값의 단위를 공유 이미지에 유지한다. 보존 시안은 합성 데이터로 구성했으며 실제 앱 캡처는 검증 후 등록한다.

2026-12-23 [알림 카피 보드](notification-copy-board.html)는 DUNE 정기·건강·목표·성취 알림, Watch 알림 및 알림함의 새 소식 28종·161개 상황별 제목·본문을 비교한다. DUNE 실제 배지 원화와 데이터 썸네일 후보, 텍스트·이모지·이미지 표현, 알림함·시스템·Watch 및 라이트·다크 미리보기를 포함한다. 합성 데이터로 만든 구현 전 문구·표현 시안이다. 비표시 WebKit에서 1,440·390·320px 폭 각각 40개 확인 항목(분류·검색·표현·기기 목업·밝기 선택·이미지 로딩·가로 넘침)을 통과했다. 2026-12-24 승인된 시안이 실제 알림 소스에 적용되었다. [실제 화면 및 기기별 검증](../phone-design-map/actual/adaptive-notification-copy-2026-12-24/index.html)을 참고한다.

2026-12-23 [Life 고정 습관 수정 시안](life-habit-pins-redesign.html)은 날짜 바로 아래에 기존 고정 습관 행을 표시한다. 고정 없음은 기존 안내 문구만 표시하며, 모든 습관 유형은 기존 기록 화면으로 진입한다. 카페인·수분 카드와 식사 기록은 아래에 이어진다.

2026-12-22 [Life 빠른 기록 균형 배치와 수분·카페인 추이 시안](life-intake-trends-proposal.html)은 시간형 고정 습관(예시 독서), 카페인, 수분에 동일한 시각적 비중을 주고, 수분·카페인 상세를 기간별 그래프와 일별 섭취 내역으로 연결하는 Astra의 초기 디자인 제안이다. 시간형 고정 습관 카드의 배치는 위 후속 시안에서 정정했다. 이전에 기록한 물과 카페인 양을 iPhone·Watch에서 한 번의 탭으로 다시 기록하는 흐름을 포함한다. 예시 수치는 합성 데이터이며 [기존 iPhone 화면](../phone-design-map/actual/coffee-intake-2026-12-13/index.html)과 [기존 Watch 화면](../phone-design-map/actual/watch-home-intake-2026-12-16/index.html)에서 이전 상태를 비교한다. [네이티브 배치 및 동기화 계약](life-intake-watch.md#수분카페인-추이-및-최근량-다시-기록)과 [검증 상태](../phone-design-map/README.md#화면-수정-시-갱신)를 확인한다.

2026-12-21 사용자 승인 [H06 신체 기록](body-records-redesign-proposal.html)과 [H21 인바디 결과](inbody-detail-redesign-proposal.html)는 측정 이벤트·출처와 지표별 추이, 결과지 전체의 시각화 계약을 보존한다. 예시는 합성 데이터로 실제 앱 캡처와 구분한다.

2026-12-21 [App Store 평점 요청 확장 시안](app-store-rating-expansion-proposal.html)은 T04 컨디션 확인(서로 다른 5일), L01 습관 기록(서로 다른 3일), H17 지난밤 수면 확인(서로 다른 3일)과 S11 설정의 직접 평가 메뉴를 제안한다. 자동 요청은 기존 운동 경로와 공통 버전별 한도를 사용하며, 안정된 화면에서 2초 후 Apple 평점 요청을 시도한다. 기존 앱 캡처를 바탕으로 만든 승인 후 구현된 인터랙티브 시안이다. [실제 화면과 기기별 결과](../phone-design-map/actual/rating-expansion-2026-12-21/index.html)를 확인한다.

2026-12-21 [운동 후 App Store 평점 요청 시안](app-store-rating-proposal.html)은 W10의 강도 입력·메모·공유를 마치고 기존 화면으로 돌아온 뒤의 제안이다. [운동 완료](app-store-rating-proposal.html?state=done) · [2초 대기](app-store-rating-proposal.html?state=wait) · [iPad 다크](app-store-rating-proposal.html?device=ipad&surface=dark) · [다른 작업 시작](app-store-rating-proposal.html?state=cancel) · [시스템 미표시](app-store-rating-proposal.html?state=silent)를 비교한다. 기존 앱 캡처에 시스템 창 예시를 합성한 승인 전 시안이다.

2026-12-21 [운동 폼 코치 고도화 시안](exercise-form-coach-proposal.html)은 P02 실시간 자세 분석, P03 운동 선택, W27 근력 운동 상세를 촬영과 영상 입력, 반복별 점수·각도·템포, 재생 및 세트 비교 흐름으로 확장하는 Astra의 구현 전 디자인 제안이다. 예시 운동과 모의 측정값으로 구성했다. 비표시 WebKit에서 390px·1280px 폭, DUNE·OCEAN 라이트·다크, 화면 26개로 208개 배치를 검증했고 반복 선택·재생·스크럽, 가림·미보정·오류·재시도와 저장 후 열기 흐름을 확인했다. 사용자 승인 후 구현했다. [실제 화면과 기기별 검증 상태](../phone-design-map/actual/exercise-form-coach-2026-12-21/index.html)를 확인한다.

2026-12-21 [H05·H20·H21 다중 날짜 CSV 가져오기와 기록 입력 버튼](inbody-csv-import.md)의 배치와 상태를 정의했다. [한국어 다크 실제 화면](../phone-design-map/actual/inbody-csv-import-2026-12-21/index.html)에서 확인했다.

2026-12-21 [H01 신체 변화 균형 그리드 시안](wellness-body-balanced-grid-proposal.html)은 사용자 승인 1안을 적용 기준으로 한다. 측정값과 날짜를 각 행에 정렬하고 최근 인바디 결과를 독립 탐색 행에 배치한다. 신체 기록 추가·인바디 가져오기 버튼은 같은 행에 놓이며 큰 글씨에서 세로로 전환한다. [수정 후 실제 iPhone 화면](../phone-design-map/actual/inbody-balanced-grid-2026-12-21/index.html)에서 같은 행의 터치 영역과 입력 경로를 확인했다.

2026-12-21 H20 입력 선택은 각 행이 바로 실행되고 하단 버튼은 측정값 검토부터 표시된다. Form과 작업 버튼을 형제 뷰로 배치하고 기존 대표 버튼과 같은 50pt 높이, Headline 굵기를 사용한다. [수정 후 실제 화면](../phone-design-map/actual/inbody-input-actions-2026-12-21/index.html).

[인바디 결과지 입력과 저장 기록 시안](inbody-report-import-proposal.html)은 H01 신체 변화, H05 기록 입력과 H06 기록 이력에서 사진·PDF 가져오기, 인식 결과 검토, 과거 측정 선택, 저장과 HealthKit 동기화 상태, 저장된 인바디 상세 및 추세 열기를 연결한다. H20 입력·검토, H21 측정 결과, H22 추이는 구현한 화면 ID다. H21 부위별 분석은 [기존 A03 근육맵](activity-muscle-map-detail-a03.html)의 앞뒤 SVG 경로를 사용하며 인바디 결과지의 양팔·몸통·양다리 판정을 각 부위에 표시한다. 예시 수치는 합성 데이터이며 Astra의 구현 전 디자인 제안이다. 2026-12-19 비표시 WebKit의 1280px·390px 폭에서 21개 상태 및 두 테마의 밝고 어두운 화면, 입력·검토·저장 흐름과 근육·체지방 전환을 확인했다. 구현한 화면의 기기별 검증은 [실제 화면 디자인맵](../phone-design-map/actual/inbody-report-import-2026-12-19/index.html)에 기록한다.

[건강 지표 추세 변화와 알림 시안](health-trend-alerts-proposal.html)은 지표 상세의 이전·최근 구간 평균, Today·Wellness의 변화 요약, 알림함과 추세 알림 설정 흐름을 보여 준다. DUNE·OCEAN의 라이트·다크에서 수면·HRV·안정시 심박수·걸음·체중의 변화와 기록 부족을 비교할 수 있다. 예시 기록과 알림 조건으로 구성한 Astra 디자인 시안이다. 실제 구현의 기기별 상태는 [건강 지표 추세 변화와 알림 실제 화면](../phone-design-map/actual/health-trend-alerts-2026-12-18/index.html)에서 확인한다. 2026-12-18 비표시 WebKit에서 1280pt·390pt 폭 각각 32개 상태의 배치와 지표·권한·날짜·알림 진입 동작을 검증했다.

[공유 카드 통합 시안](social-share-cards.html)은 건강·생활 11종과 운동 이미지 3종의 공유 진입점, 미리보기, 시스템 공유 시트 예시를 연결한다. 헤더에는 상세 이동을 두고 하단에는 독립된 공유 버튼을 둔다. [11종 모아보기](social-share-cards.html?overview) · [하루 타임라인](social-share-cards.html?card=timeline) · [오늘 운동량](social-share-cards.html?card=load) · [신체 나이](social-share-cards.html?card=age) · [운동 공유 옵션](social-share-cards.html?card=workout). 12개 테마, 라이트·다크, 피드·스토리 비율, 날짜 표시, 기록 누락과 재시도를 비교한다. 모든 값과 경로는 합성 예시다. [14종 실제 화면 (iPhone·iPad·Duo 접힘·펼침)](../phone-design-map/actual/unified-share-2026-12-18/index.html) · [기존 5종 선정 기준](../../brainstorms/2026-12-15-social-share-cards.md)과 [기존 앱 캡처](../phone-design-map/actual/hero-share-2026-12-15/index.html)는 이전 구현을 설명한다.

A01·A22·A23 [오늘 운동량](today-workout-load.md)은 Activity 요약과 범위 근거, 운동별 기여의 상태와 화면 이동을 정한다.

<a id="red-breath"></a>

2026-12-12 [붉은 호흡의 iPhone 네 탭](../theme-map/themes/red-breath-direction.html)은 고유 원화와 반복 모션을 사용한다. 그림의 핵심을 제목 오른쪽에 두고 하단을 본문 배경색으로 연결한다. 제목·점수·그래프는 같은 위치에서 읽을 수 있다.

| 탭 | 원화 | 움직임 |
|---|---|---|
| Today · T03 | 나만의 결승선 | 리본의 색이 대각선으로 이동 |
| Activity · A01 | 벽을 들어 올리다 | 바벨 원판 중심에서 주홍빛이 퍼짐 |
| Wellness · H01 | 벽을 치료하는 날 | 밴드의 주홍빛이 천천히 짙어졌다 옅어짐 |
| Life · L01 | 다음 칸을 그리다 | 마지막 계단에 주홍색이 차올랐다 돌아옴 |

선택한 탭에서 계속 왕복하고 동작 줄이기에서는 완성된 원화를 정지 상태로 보여준다. 라이트·다크와 좁은 화면에 같은 정보 배치를 쓴다. 위 동작은 브라우저 시안 범위다.

2026-12-12 [붉은 호흡 · 위젯과 Apple Watch](red-breath-widgets-watch.md)에 정지 원화의 위치와 건강·운동 정보의 대비 기준을 정리했다.

2026-12-26 [다음 세트 조정](next-set-coach.html)은 워치 40·46mm의 휴식 타이머와 추천 상세 및 iPhone 세트 비교를 예시 기록으로 보여준다. 적용, 유지, RPE 수정, 기록 부족, 연결 끊김, 모델 불가와 늦은 응답을 확인할 수 있다.

2026-12-06 [최근 추가 화면 12종 재설계](recent-screen-redesign.md)는 Today·Wellness 섹션과 운동·습관의 상세 상태를 다시 배치한다.

2026-12-01 [두 항해 테마의 원화·정보 배치 기준](maritime-theme-editions.md)을 추가했다. 붉은 항적과 정적을 가르는 손의 제목 뒤 초점, 건강 정보 의미색, 단발 움직임과 정지 상태, 기기별 크롭을 정한다. 기존 아홉 테마의 배치 기록은 당시 기준으로 아래에 보존한다. 실제 캡처는 별도 등록 전까지 미완료다.

2026-11-19 아홉 테마에서 T03·A01·H01·L01의 그림은 화면 제목 뒤에 놓인다. 점수와 그래프는 카드의 전체 내용 폭을 사용한다. 컨디션 T04, 운동 준비도 A02, 가져온 운동 기록 W28, 웰니스 점수 H02, 관측 수면 T06, 습관 주간 보고서 L08도 같은 위계와 짧은 그림 배경을 따른다. [네 탭과 공통 상세 시안](../theme-map/themes/artist-editions.html) · [앱 적용 맵](../theme-map/app-contract.md)

2026-11-19 [SAKURA 만개 시안](../theme-map/themes/sakura-calm-direction.html)은 T03 상단에 꽃가지 전경을 두고 A01·H01·L01의 카드 오른쪽에는 각각 큰 꽃송이, 먼 산 아래의 벚나무, 늘어진 꽃가지를 배치한다. 떨어지는 낱꽃잎은 원화 영역 안에서만 움직인다.

2026-11-18 [FOREST 배치와 안개 시안](../theme-map/themes/forest-green-direction.html)은 T03 상단에 숲 전경을 두고 A01·H01·L01의 첫 카드에는 수관·먼 능선·줄기를 각각 배치한다. 좁은 폭과 큰 글씨, A01 주간 기록을 펼친 상태에서는 장식을 카드 하단으로 보내 점수·근거·버튼의 읽기 공간을 확보한다.

2026-11-18 [OCEAN 파도 배치](../theme-map/themes/ocean-cool-direction.html)는 T03 상단과 A01·H01·L01 첫 카드 오른쪽 아래를 사용한다. 카드 하단의 장식 영역을 점수·근거·상세 버튼 아래에 따로 확보한다.

2026-11-14 후속 작업은 [T12 수치 강조 계약](notification-message-detail-proposal.md)과 [Watch 시간 우선 유산소 현재 존 계약](watch-cardio-time-zone-proposal.md)을 따른다. 테마 시안과 실제 캡처 검증을 구분한다.

2026-11-05 [H07·P06 자세 기록 상세 배치 계약](posture-record-detail-h07.html)은 저장된 점수 다음에 실제 평가 항목의 값·상태·신뢰도를 두고, Front/Side 사진과 원래 행동을 뒤에 둔다. [정적 DUNE 시안](../theme-map/themes/dune-posture-record-detail-h07.html)은 실제 기록이나 앱 캡처가 아니다. H07·P06의 현재 소스 `1514deb7`에서 네 프로필의 핵심 검사 11건과 실제 PNG/AX 20쌍을 검토했다. [실제 화면과 검증 범위](../full-redesign-map/review/h07-p06-posture-native-2026-11-05/index.html)는 English·Light 및 Duo 0°/180°이며 원래 90° FOLD 실패는 별도로 보존한다.

2026-11-05 [H06 신체 기록 이력 배치 계약](body-history-h06.html)은 기존 날짜·측정값·수동 편집 메뉴·Apple Health 읽기 전용 행을 유지하며, 세 값의 원래 아이콘과 DUNE 신체 색의 캡슐을 한 행 구성요소로 묶는다. 수동 muscle은 Muscle Mass (kg), Apple Health의 HealthKit lean 값은 Lean Body Mass로 접근성 이름을 구분한다. 밝은 화면의 아이콘만 같은 신체 색을 진하게 표시해 두 kg 값의 기호를 읽을 수 있게 한다. [정적 표현 시안](../theme-map/themes/dune-body-history-h06.html)은 예시이며 실제 앱 캡처가 아니다. 검증 완료한 H05 입력 Form과 별개다. 일반 iPhone·iPad·Duo 접힘·펼침의 기존 여섯 사례와 실제 PNG/AX 12쌍은 [H06 네이티브 갤러리](../full-redesign-map/review/h06-body-history-native-2026-11-05/index.html)에서 확인한다.

2026-11-05 [H05 신체 기록 입력·수정 배치 계약](body-record-form-h05.html)은 한 네이티브 Form의 날짜·세 측정 필드·메모·키보드·고정 저장 행동과 큰 글씨 스크롤을 정한다. [DUNE 표현 시안](../theme-map/themes/dune-body-record-form-h05.html)의 값은 설명용이며 새 앱 캡처가 아니다. H05 편집은 같은 ID이고 H06 이력 화면은 별개다.

2026-11-05 [H04 두 지표 기간 비교 배치 계약](wellness-metric-comparison-h04.html)은 하나의 날짜 범위와 두 독립 값 축, 두 네이티브 지표 피커, 다섯 기간·큰 글씨 세로 배치를 정한다. [DUNE 표현 시안](../theme-map/themes/dune-metric-comparison-h04.html)의 값은 설명용이며 현재 소스의 네이티브 캡처가 아니다. [새 실제 화면](../full-redesign-map/review/h04-metric-comparison-native-2026-11-05/index.html)은 유효 사례 5건과 PNG/AX 31쌍을 별도로 보존한다.

A15 피로도 계산 설명은 [전용 배치 계약](activity-fatigue-algorithm-a15.html)을 따른다. 시안은 실제 캡처가 아니다.

A11 운동 일관성 상세는 [배치 계약](activity-consistency-detail-a11.html)과 [테마 시안](../theme-map/themes/dune-consistency-detail-a11.html)을 따른다. 예시이며 네이티브 캡처가 아니다.

H03 수면 예측 상세와 이를 공유하는 T15 알림 수면 상세의 로드 완료 상태는 [전용 배치 계약](sleep-prediction-detail-h03.html)을 따른다. 기존 링·신뢰도·요인·팁을 한 열에서 읽고 큰 글씨에서는 세로로 쌓는다. 이 HTML은 시안이며 실제 앱 캡처가 아니다.

T14 운동 알림의 누락된 대상 화면은 [전용 배치 계약](notification-target-not-found-t14.html)을 따른다. 원래 문구·아이콘·선택 가능한 실제 ID와 시스템 뒤로가기를 보존하며, iPhone·iPad·Duo의 큰 글씨에서도 한 열 스크롤로 읽는다. 이 HTML은 시안이며 새 실제 앱 캡처가 아니다.

2026-10-28 Today 지표의 Wellness 표현과 동일 행 높이는 [상태/배치 계약](today-case-matrix.md), [새 실제 화면](../full-redesign-map/review/today-wellness-metrics-2026-10-28/index.html)을 따른다. 큰 글씨 한 열과 홀수 전체 폭은 유지한다.

2026-10-28 H01 오늘 밤 수면은 큰 예측 점수·달 상징·0–100 가로 게이지와 실제3단계 신뢰도 배지·팁 영역을 사용한다. [배치 계약](wellness-redesign-proposal.md)과 [실제 화면](../full-redesign-map/review/wellness-prediction-visual-2026-10-28/index.html)을 함께 따른다. 큰 글씨는 세로 전환한다.

2026-10-28 H01 최근 수면은 적은 기록에서도7일 날짜 위치와16pt 막대 폭을 유지한다. 누락일은 비워 두고 큰 글씨의 날짜 축은 첫날·중간·마지막을 표시한다. [후속 계약](wellness-redesign-proposal.md)과 [새 실제 화면](../full-redesign-map/review/wellness-sparse-sleep-2026-10-28/index.html)을 따른다. 테마 팔레트·카드·탭 순서는 유지한다.

[4탭 레이아웃 맵](index.html)은 Today(T03), Activity(A01), Wellness(H01), Life(L01)의 정보 순서와 화면 폭·큰 글씨 전환을 시각적으로 정한 **구현 기준 시안**이다. 값과 그래프는 설명용이며 실제 건강 기록이나 앱 캡처가 아니다. 상세·설정·Watch 등 4탭 밖의 화면을 설계할 때는 이 디렉터리에 화면별 맵을 별도로 만들고 아래 목록 및 `index.html`에서 연결한다.

[DESERT HORIZON 4탭 전체 배치 시안](../theme-map/themes/dune-final-four-tab.html)은 2026-10-22 첫 화면 UX와 Wellness 상세 목적지 분리 이후의 첫 카드부터 마지막 섹션까지 카드 구성·문구·행동을 제안한다. 밝음·어두움과 기기 폭·큰 글씨·기록 없음 전환을 제공한다. 알림함 통합, 상단 기록 진입, 운동 구성, 테마 표면은 현재 코드에 반영했으며 [구현 기준과 남은 검증](desert-horizon-final.md)에 상태를 기록한다. 시안과 2026-10-22 캡처는 이번 구현의 실제 캡처나 런타임 합격 증거가 아니다.

[8개 테마 전체 디자인 개편 맵](../full-redesign-map/index.html)은 이 4탭 레이아웃을 모든 테마와 화면군에 적용하는 목표·구현 순서다. WATER LILIES의 신규 테마화도 그 맵에서 추적한다.

미리보기 폭은 이번 실제 캡처 기기의 논리 폭(iPhone 402pt, Duo 외부 세로 466pt, Duo 내부 펼침 가로 951×669pt, iPad 1032pt)이다. 캡처 기기가 바뀌면 표시 폭과 배치 전환을 다시 대조한다.

2026-10-28 현재 Today Compact·Activity Flow·Wellness Flow는 104pt 전용 링을 사용한다. Life는 기존 공유 링을 유지한다. Activity는 실제 준비도 점수, Wellness는 실제 웰니스 점수, Life는 오늘 완료 수/대상 수를 표시한다. 수치가 없으면 빈 상태를 사용하며 임의 점수나 완료율을 만들지 않는다. Wellness 접근성 글씨 크기는 외부 점수와 한 열 근거를 사용한다. 아래 124pt 비교 기록은 2026-10-22 당시의 검증 이력이다.

Today T03의 큰 제목은 시스템 스크롤에 따라 접히고 펼쳐진다. 상단 근처에서 멈춘 부분 스크롤은 그대로 유지하며, 감속 종료를 이유로 자동으로 맨 위에 정렬하지 않는다. 맨 위로 이동하는 프로그램 동작은 Today 탭 재선택처럼 명시적인 사용자 행동에서만 수행한다. 상단 복귀·실제 당겨서 새로고침의 손 해제 중 제목과 첫 카드가 연속적으로 움직여야 한다.

2026-12-13 Today의 날짜 선택은 [상단 달력 버튼](today-date-navigation-proposal.html)을 사용한다. 과거 날짜를 조회해도 큰 제목은 Today이며, 본문 첫 줄에 조회일과 오늘 복귀를 표시한다. [T03·T20·T21 개발 빌드 캡처](../phone-design-map/actual/today-navigation-2026-12-13/index.html)에서 기기별 확인 범위를 볼 수 있다.

Life의 링 옆에는 현재 진행 상태를 설명하는 문장을 둔다. 히어로에서 개별 습관 3개를 다시 나열하지 않으며, 개별 기록·실행은 아래 습관 목록에 둔다. 히어로의 오늘 행동은 기존 체크리스트로 연결한다.

이 Life 배치는 [2026-10-22 실제 화면 15장](../full-redesign-map/review/life-hero-narrative-2026-10-22/README.md)에서 전용 iPhone 402pt·440pt, iPad, Duo 접힘·펼침의 밝음·어두움·최대 글씨로 확인했다. Today는 카드 전체를 컨디션 상세 링크로 사용하고 탭 전환 버튼을 두지 않는다. Activity는 긴 조회 중에도 주 카드·운동 진입을 표시한다. Wellness는 날짜가 붙은 최근 수면 기록·유효한 7일 평균을 구분하고, iPad에서는 두 열로 배치한다. 신체 기록은 예측 다음에 둔다. 이 세 화면의 [새 iPhone·iPad 실제 캡처 12장](../full-redesign-map/review/first-fold-ux-2026-10-22/README.md)은 별도로 보존했다.

나머지 7개 테마의 Life 기본 글씨도 [전용 iPhone 밝음·어두움 실제 화면 14장](../full-redesign-map/review/life-seven-themes-2026-10-22/README.md)에서 링 옆 설명과 체크리스트 행동을 대조했다. 해당 테마의 다른 기기·접근성 상태를 통과한 것으로 확대하지 않는다.

2026-10-22 전용 Duo 접힘 세로·펼침 가로에서 [4탭 밝음·어두움 실제 배치](../full-redesign-map/review/duo-four-tab-hero-rings-2026-10-22/README.md)를 확인했다. 접근성 프레임은 124pt 원 바깥의 11pt 획도 포함하므로, 테스트는 Today의 실제 링 프레임과 다른 세 탭을 비교한다. Duo 펼침 미리보기는 해당 가로 캡처와 같은 951×669pt 비율이다.

[Activity·Life 히어로 흐름과 근거 승인안](activity-life-hero-proposal.md)은 공통 링에 구성 점수·저장된 준비도·습관 완료 기록을 더하는 2026-10-25 구현 대상이다. 과거 습관 분모는 복원하지 않는다.

2026-10-31 [A07 운동 종류 상세 배치](activity-exercise-type-detail-a07.html)는 실제 유형별 시간·칼로리·세션, 조건부 거리/무게 볼륨, 4기간 분 추세, 건강 앱 최근 세션의 읽기 순서를 제안한다. 수치·도형은 설명용이며 원본 네이티브 Week/Month 캡처는 현재 확인 대기다. [테마 표현](../theme-map/themes/dune-exercise-type-detail-a07.html)은 별도 정적 시안이다.

2026-10-31 [A08 부상 위험 상세 배치](activity-injury-risk-detail-a08.html)는 실제 평가 점수·단계, 공급된 요인과 최대 요인 대비 상대 막대, 원래 권장 문구 및 nil/0점 분기를 구분한다. [DUNE 밝음·어두움 표현](../theme-map/themes/dune-injury-risk-detail-a08.html)은 정적 제안이다. DEBUG 점수42/두 요인은 라우트 검증용이고 원본 네이티브 캡처는 아직 확인 대기다.

2026-10-31 [A09 주간 운동 보고서 배치](activity-weekly-report-detail-a09.html)는 실제 기간·총 kg/분/세션/활동일/정규화 강도와 조건부 요약·하이라이트·근육별 바를 제안한다. [DUNE 테마 표현](../theme-map/themes/dune-weekly-report-detail-a09.html)은 정적 시안이다. 원본 iPad의 DEBUG 보고서 화면은 별도 실제 이미지로 확인됐으며 시안의 값은 그 이미지가 아니다.

2026-11-03 [A10/T16 개인 기록 상세 배치](activity-personal-records-detail-a10-t16.html)와 [DUNE 밝음·어두움 표현](../theme-map/themes/dune-personal-records-detail-a10-t16.html)은 공통 화면의 정적 시안이다. 일·주를 포함한 다섯 기간과 실제 값·원래 아이콘·보상·두 경로를 보존한다. 앱 캡처가 아니다.

## 화면별 맵 목록

2026-12-23 [전체 획득 배지 기념 포스터 Astra 승인 시안](badge-grand-collection-share-proposal.html)은 별의 왕관·명예의 전당과 피드·스토리 공유를 비교한다. 날짜와 QR 코드는 기본 활성화하며 예시는 합성 획득 이력이다. 네이티브의 두 장식 포스터는 획득한 배지 중 같은 그림과 각인을 횟수로 합쳐 한 장으로 공유한다. 96종을 넘는 경우 같은 조형의 메달을 통합하고 남은 수량은 기타 배지에 합산한다. 전체 획득 수를 유지하며 공유 형식은 단일 JPEG이다. 기존 대표 배지 요약 포스터도 선택할 수 있다. [최종 실제 앱 캡처](../phone-design-map/actual/badge-collection-single-image-2026-12-23/index.html)에서 변경된 공유 동작을 확인할 수 있다.

두 장식 포스터의 배경, 프레임, 리본, 제목 및 광택은 선택한 테마의 라이트·다크 팔레트를 사용한다. 사막 기본 장식과 배지 본연의 원화를 유지하며 다른 테마에는 해당 Life 원화의 분위기를 더한다. [테마 선택 실제 화면](../phone-design-map/actual/badge-collection-theme-2026-12-23/index.html)에서 변경 결과를 확인할 수 있다.

2026-12-21 [전체 배지 도감 Astra 승인안](badge-universe.md)은 운동·수면·컨디션·레디니스·웰니스·생활의 시리즈, 단계, 기록 복원과 공유의 화면 배치를 정의한다.

2026-12-21 [Game Center 운동 경쟁 조작형 시안](game-center-competition-proposal.html)과 [경쟁 규칙·데이터 설계](../../plans/2026-12-21-game-center-competition.md)를 추가했다. Activity의 경쟁 진입, 종목별 순위, 친구 대결, 공개 동의와 갱신 상태를 연결하는 승인 검토용 Astra 제안이다. 실서비스 연동 및 실제 앱 화면 캡처는 구현 이후 검증한다.

[주간 운동 리그·5K 메달 Astra 재디자인 시안](competition-medals-proposal.html)은 실제 앱의 종목별 엠블럼을 기본 배지 컬렉션과 어울리는 입체 금세공·법랑 원화로 발전시키는 제안이다. 현행 화면과 새 원화를 비교하며 실제 표시 크기 및 밝음·어두움 배경을 검토한다. [실제 앱 적용 화면](../phone-design-map/actual/competition-medals-2026-12-23/index.html)과 검증 출처를 함께 확인할 수 있다.

iPhone의 [1대1 대결 공유 설정](game-center-competition-proposal.html?scene=settings)에서는 주간 활동을 선택한 경우에만 대결 점수 공유를 별도로 켤 수 있다. 시작할 때는 꺼져 있다. A24의 친구 대결을 누르면 동의 전에는 A27 공개 설정으로, 동의 후에는 Game Center로 이동한다. 운동을 수정해도 이번 주 대결 최고 점수는 낮아지지 않으며 공개를 꺼도 이미 보낸 점수는 남는다.

2026-12-23 [누적 중량 Astra 승인 시안](competition-iron-total-proposal.html)은 주간 활동과 5K 타임 옆에 세 번째 종목을 둔다. A25에서 이번 주 누적 중량과 순위를 보고 A28에서 직접 입력한 완료 세트를 운동별로 펼쳐 본다. A26에는 이번 주·지난주와 전 세계·친구 순위가 있다. A29·A30은 공개할 점수와 동의 상태를 보여 준다. 시안 상단에서 종목명만 한국어(누적 중량), [영어(Iron Total)](competition-iron-total-proposal.html?lang=en), [일본어(累計重量)](competition-iron-total-proposal.html?lang=ja)로 바꿀 수 있다. 모든 기록과 순위는 예시다.

2026-12-21 [통합 배지 컬렉션 승인 시안](unified-badge-collection.md)을 추가했다. 운동 메달 및 누적 목표, 기념일 컬렉션과 진입을 연결한다.

2026-12-19 [TestFlight Siri 구간 낭독 진단 시안](testflight-siri-diagnostics.html)과 [배치·검증 기준](testflight-siri-diagnostics.md)을 추가했다. S01의 테스트 빌드 진입 및 iPhone/Watch 알림 옵션·수동 관찰 상태의 조작형 시안이다. 실제 앱 캡처와 기기 낭독 검증은 구현 후 기록한다.

2026-12-18 [오늘 인사이트와 하루 타임라인 실제 화면](../phone-design-map/actual/today-visual-insight-timeline-2026-12-18/index.html)을 연결했다. [비주얼 시안](today-insight-timeline-visual.html)과 캡처 출처를 구분한다.

2026-12-16 [오늘 인사이트 조작형 시안](today-insight-prototype.html)과 [T03·T21·T22 배치·데이터 계약](today-insight-t03-t22.md)을 추가했다. 합성 기록으로 아침, 운동 기록 수신 전후, 저녁, 누락, 조회 실패, 과거 날짜와 측정 근거 복귀를 탐색한다.

2026-11-21 [설정 허브 승인 시안](settings-hub/index.html)과 [현재 네이티브 배치·이전 42행 Form 기록](settings-s01.html)을 연결했다. 시안은 정적 제안으로 보존하고, 현재 구현의 기기별 화면과 검증 범위는 [신규 실제 화면 맵](../phone-design-map/actual/settings-hub-2026-11-21/index.html)에서 구분해 확인한다. [구조·근거](settings-hub/README.md).

2026-10-31 [A06 Training Volume 상세 배치](activity-training-volume-detail-a06.html)는 실제 네 기간·네 현재/이전 지표·1W 주간 목표 링과 긴 기간의 실제 활동일 건수/별도 주간 참고·한 날짜 범위·도넛 세 모드·분 단위 일별 차트와 조건부 하위 그래프를 보존하는 제안이다. HTML 숫자는 예시이며 실제 앱 캡처가 아니다. [구현 계획](../../plans/2026-10-31-a06-training-volume-detail-redesign.md)과 [테마 표현](../theme-map/themes/dune-training-volume-detail-a06.html)을 함께 본다.

2026-10-31 [A03 근육 지도 상세 · A04 3D 진입 비활성화](activity-muscle-map-detail-a04.md)는 2D 선택, compact/regular 배치와 기존 테마 유지 계약이다. 실제 화면 캡처와 구분한다.

2026-10-31 [T13 알림 대상 없음 배치](notification-destination-unavailable-t13.html)는 기존 설명·뒤로 가기·실제 알림 ID를 유지하는 상세 화면의 한 열 계약이다. 정적 시안이며 실제 캡처가 아니다.

2026-10-31 [T09 아침 브리핑 배치 계약](morning-briefing-proposal.md)은 일출 히어로 뒤에 회복·가이드·주간·조건부 날씨를 배치한다. [보존 시안](../theme-map/themes/dune-morning-briefing.html)은 예시로, 실제 앱 캡처와 구분한다.

2026-10-31 [T02 iCloud 동기화 동의 배치](cloud-sync-consent-t02.html)는 앱 시작 시트의 히어로→세 설명→두 선택, 폭·큰 글씨·동작 계약을 정한다. HTML은 구현 기준 시안이며 실제 앱 캡처가 아니다.

2026-10-30 [Siri 건강 정보 질의 SQ01–SQ14](siri-health-queries-proposal.md)와 [기능별 비주얼 시안](../theme-map/themes/dune-siri-health-queries.html)을 추가했다. 최근 운동·주간 운동량·세트·개인 기록·유산소·신체 최신값/추세·수면·컨디션·기간 비교·화면 문맥·메모 검색·보고서 공유·긴 분석의 V1/V2, 밝음/어두움, 폭·큰 글씨·데이터 상태를 비교한다. Watch 짧은 응답 3개를 함께 보존한다. 합성 데이터의 브라우저 제안이며 실제 Siri·앱 구현·실제 화면 캡처가 아니다.

2026-10-26 [4탭 히어로 제목 표기](hero-heading-style.md)는 첫 카드 상단을 CONDITION·READINESS·WELLNESS·HABITS로 통일하는 공통 개편 기준이다. 영어 대문자 제목과 사용자 언어 설명을 구분하며 네이티브 적용 완료를 의미하지 않는다.

2026-10-26 [Today 재설계 방향](today-restart-proposal.md)은 여백·글씨 크기 변화 문제를 다시 검토하는 새 제안이다. [Compact·Metrics·Editorial](../theme-map/themes/dune-today-restart.html)를 비교한 뒤 Compact를 선택했다. 아래 네이티브 적용 기록과 실제 화면을 현재 기준으로 따른다.

[Today 전체 상태·배치 계약](today-case-matrix.md)에 현재 표시 조건, 12개 데이터 상태, 시간대 경계, 오래된 기록, 큰 글씨·언어·기기 폭, 진입과 빈 그래프 처리 기준을 정리했다. 기본 DUNE 테마를 유지하는 전체 스크롤 시안이다.

| 범위 | 맵 |
|---|---|
| Today T03·Activity A01·Wellness H01·Life L01 | [4탭 레이아웃 맵](index.html) |
| Today T03·T21 → Life L01 빠른 기록 | [실제 화면 기반 시안](life-quick-record-actual-screen.html) · [배치와 상태 계약](life-quick-record-t03-l01.md) |
| Wellness H01 · 적용된 Flow와 보존된 Compact 제안 | [현재 배치](index.html#wellness) · [실제 화면](../full-redesign-map/review/wellness-flow-2026-10-28/index.html) · [원본 시안/계약](wellness-redesign-proposal.md) |
| DESERT HORIZON 4탭 상세 배치 | [밝음·어두움 시안](../theme-map/themes/dune-final-four-tab.html) · [상세 계약](desert-horizon-final.md) |
| Today 하단 읽기 위계 | [회복·스트레스·요약 V2](today-reading-proposal.md) · [원본 대비 시안](../theme-map/themes/dune-today-reading.html) |
| Today T03 요약 · 본문 더 보기 선택 후 | [세부 배치·펼침 기준](digest-read-more-refinement.md) · [핵심 먼저·한 문장 먼저·지표 행 비교](digest-read-more-refinement.html) |
| Today 알림함·새로운 소식 | [알림함 배치·상태·목적지](notification-inbox-proposal.md) · [시안의 종 아이콘](../theme-map/themes/dune-final-four-tab.html) |
| Today T11 → T16 새 배지 획득 | [전체 화면 공개 시안](notification-badge-reveal-t16.md) |
| Activity A03 근육 지도 상세 · A04 진입 | [2D 선택·3D 진입 비활성화 계약](activity-muscle-map-detail-a04.md) |
| Activity 운동 구성 상세 | [근력·유산소와 부위별 구성 배치](exercise-mix-detail-proposal.md) · [4탭 시안](../theme-map/themes/dune-final-four-tab.html) |
| Activity·Wellness·Life 기록 진입 | [상단 추가 버튼·메뉴 배치](record-entry-navigation.md) · [4탭 시안](../theme-map/themes/dune-final-four-tab.html) |
| iOS 위젯·휴식 라이브 액티비티 | [크기·상태별 배치 기준](widget-live-activity-proposal.md) · [DESERT HORIZON 추가 시안](../theme-map/themes/dune-widget-live-activity.html) |
| Watch H01·H02·H03 홈 카드 | [Watch 홈 스크롤 맵](watch-home-scroll.html) |
| Watch 성취 알림 | [효과·알림 흐름 시안](watch-celebration-notifications.html) · [데이터와 동작 설계](watch-celebration-notifications.md) · [실제 기기별 화면](../phone-design-map/actual/watch-celebration-2026-12-18/index.html) |
| Watch C01·C03·C04 유산소 세션 | [Watch 유산소 세션 맵](watch-cardio-session.html) |
| Watch C14·C15 러닝 거리 우선·C16 음성 제어·C17/C18 안내 설정 | [러닝 거리·음성 기준](watch-running-feedback.md) |
| WLA01 Watch 운동 Live Activity | [Watch 운동 Live Activity 맵](watch-workout-live-activity.md) |
| W25·W27·Watch F07 머신 유산소 레벨 변화 | [머신 유산소 레벨 기록 맵](cardio-level-history.html) |
| Watch C10·F07 · iPhone W25·W27·W28 운동 지표 기록 | [층수와 종목별 지표 배치](workout-metric-recording-proposal.md) · [상태별 시안](../theme-map/themes/dune-workout-metric-recording.html) |

새 화면 맵에는 화면 ID, 대상 기기·상태, 정보 순서, 행동 경로, 빈 상태와 접근성 전환을 명시한다.

운동 메뉴의 [GymKit 안내와 W28 운동 출처](gym-equipment-proposal.md)는 iPhone·Watch의 근접 감지 절차와 저장된 운동 출처 표시를 설명한다.

## 세 맵의 역할

| 맵 | 기준 | 확인 방법 |
|---|---|---|
| [테마 맵](../theme-map/index.html) | 8개 구현 테마의 색·장면·링·움직임 | 테마 시안·manifest·README 동기화 |
| [레이아웃 맵](index.html) | 4탭 정보 순서, 히어로, 행동, 반응형 배치 | 계획서와 코드·실제 화면 대조 |
| [실제 화면 디자인맵](../phone-design-map/actual/index.html) | 현재 빌드의 시뮬레이터 화면 | 새 PNG·캡처 출처·육안 확인 |

## 디자인 변경 절차

1. 변경할 화면 ID와 compact, regular, Duo 자세, 큰 글씨 중 영향받는 상태를 정한다.
2. 해당 화면의 레이아웃 맵을 먼저 갱신한다. 이번 4탭 출시 범위가 바뀌면 [상세 구현 계획](../../plans/2026-10-17-ux-visual-rollout.md)도 갱신하고, 다른 작업은 그 작업의 계획을 따른다. 테마 표현도 바뀌면 테마 맵을 먼저 갱신한다.
3. 코드를 변경하고 탭별 정보 순서·CTA 목적지·빈 상태를 맵과 대조한다.
4. 영향받는 화면을 실제 시뮬레이터에서 다시 캡처해 실제 화면 디자인맵을 갱신한다. 캡처할 수 없으면 구 버전 이미지를 새 구현의 증거로 사용하지 않고 화면 ID·기기·이유를 기록한다.

맵의 DUNE 색은 레이아웃 식별용이다. 실제 테마별 팔레트는 테마 맵과 앱의 `AppTheme` 토큰을 따른다.

2026-10-26 [Today 세 시안 나란히 비교](../theme-map/themes/dune-today-comparison.html)를 추가했다. 세 화면을 동일 조건에서 동시에 볼 수 있고 기본 DUNE 테마와 기존 상태 계약은 유지한다.

2026-10-26 Today 방향은 **Compact 선택**으로 기록했다. [링 안정화·전체 적용 계획](../../plans/2026-10-26-today-compact-layout-and-ring.md)을 기준으로 숫자 중심, 고정 기하, 외부 CONDITION 레이블과 조밀한 아이콘/수치 간격을 적용한다. 이 문단은 방향 선택 시점의 기록이며 현재 구현 상태는 아래 네이티브 적용 항목을 따른다.


## Today Compact 네이티브 적용 진행 (2026-10-26)

Today만 104pt 전용 링과 외부 CONDITION, 고정 그래프 높이·자연 확장 범례, 조밀한 카드·종목별 운동 행으로 옮겼다. 다른 세 탭은 기존 공유 링과 배치를 유지한다. 브라우저 세 시안과 실제 앱 캡처는 계속 구분한다. 네이티브 빌드·번역 형식 검사는 통과했으며, 실제 UI seed와 행 중앙 hit-area 문제를 확인해 수정했다. 선택·저장·홀수 전체 폭 최종 검사는1/1 통과했고 영향 기기별 실제 화면을 새로 보존했다. 나머지 Today 관련20개도 통과했으며 모든 상태 검증 완료를 뜻하지 않는다.

현재 네이티브 근거는 [Today Compact 실제 화면](../full-redesign-map/review/today-compact-2026-10-26/index.html)에 보존한다. 기본 글씨 캡처와 큰 글씨/상태 검사는 별도로 기록하며 Duo 내부 가로의 미검증을 유지한다.

## Activity 개편 시안 (2026-10-26)

[Compact / Training](../theme-map/themes/dune-activity-redesign.html)은 사용자 선택인 Today Compact의 테마·링·간격·큰 글씨 규칙을 Activity에 이어가는 두 방향이다. 현재 순서를 조밀하게 다듬는 Compact와 운동 선택을 앞당기는 Training을 비교하며 [데이터·상태·배치 계약](activity-redesign-proposal.md)에 범위를 기록했다. A01 방향 제안이며 앱 구현·실제 화면 캡처가 아니다. 이전 Activity·Life 히어로 승인안의 구현 상태와 이번 새 제안의 승인 상태를 구분한다.

Activity 후속 시안은 개인 기록에 금빛 메달·최고 값·개선량을 더하고, 준비도 구성은 100점 기준 가로 막대로 비교한다. [현재 계약](activity-redesign-proposal.md)에 제목 헤더·달성 이력과 함께 기록했다.

2026-10-26 [Astra 자문·타 앱 조사·전체 정보구조](activity-information-architecture-study.md)를 추가했다. Activity 비교에 Flow를 추가하고 운동 선택/성취를 분석보다 앞당겼다. 꾸준함·kg 볼륨·부하·부담의 의미와 최근 운동일 합계를 구분하며 현재 집계가 다른 주간 통계/보고서는 보존한다.

2026-10-26 [최종 통합안](activity-final-proposal.md)에서 모든 피드백을 반영한 Flow 한 화면을 제시한다. 이 문서의 비교/조사 기록은 보존하며 최종 전용 시안은 별도 파일에서 연다.

## Activity Flow 네이티브 적용 · 2026-10-27

[A01 현재 배치](index.html#activity)는 상태→선택→기록/성취→분석의12카드다. [실제 화면](../full-redesign-map/review/activity-flow-2026-10-27/index.html)과 [최종 계약](activity-final-proposal.md)을 함께 따른다. 개인 기록의 값과 미니 그래프를 서로 다른 줄로 두어 iPad 반폭에서도 생략을 방지한다. 제목은4탭영어대문자이며 준비도100점막대·실제보상/심박·범례·시간/칼로리·보고서/구성을 적용했다. 전체 회귀와 수집 시간 초과는 실제 화면의 검증 기록에서 구분한다.

## Wellness 개편 시안 · 2026-10-27

[Flow / Compact](../theme-map/themes/dune-wellness-redesign.html)는 Today Compact·Activity Flow의 개편 기록을 이어가는 H01 구현 전 제안이다. 권장 Flow는 점수→최근 수면→오늘 밤 예측→건강 지표→신체→자세/부상 순서이며 활성 부상은 예측 다음에 표시한다. Compact는 기존 점수/수면 묶음과 순서를 정돈한다. WELLNESS·104px 링·네 항목의100점 막대·제목 옆 전체 헤더 상세·큰 글씨 외부 점수를 공유한다. 후속 요청의 골드 히어로·건강 지표 면적/수치·신체 항목별 비교·촬영 안내와 점수 강조를 반영하고 Astra에게 두 차례 자문받았다. [데이터 제약·비교 예시·검증 범위](wellness-redesign-proposal.md), 초기 원본·최신PNG20장·80개 배치/20개 상태/60개 동작과 마지막 아이콘24개 한정 배치 기록을 함께 보존했다. 이 문단은 2026-10-27 구현 전 시안의 보존 기록이다. 2026-10-28 Flow를 네이티브에 적용했고 [현재 H01 배치](index.html#wellness)와 [새 실제 화면·검증 범위](../full-redesign-map/review/wellness-flow-2026-10-28/index.html)를 현재 기준으로 따른다. Compact와 예시 수치의 브라우저 PNG는 시안으로 남긴다.

## Life 통합 개편 시안 · 2026-10-28

[Flow 통합 시안](../theme-map/themes/dune-life-redesign.html)과 [분류·행동·데이터 계약](life-redesign-proposal.md)을 추가했다. Today Compact·Activity Flow·Wellness Flow를 대조하고 Astra의 독립/2차 의견을 통합했다. 오늘 실행→주간 목표→다가오는 일정→자동 기록→실천 패턴/돌아보기→관리 순서를 권장한다. 기존 일정 분리를 보존하고 목적별4그룹은 보조 탐색으로만 적용한다. 작은 횟수/시간/메뉴 버튼과 저장 전 검증·현재목표의 과거통계 소급 위험을 후속 구현 계획에 포함했다. 밝음/어두움·폭·글씨·상태·로컬 입력을 비교하는 예시 시안이며 현재 Life 앱/실제 화면맵은 변경하지 않았다. [두 계획 통합 실행안](../../plans/2026-10-28-life-tab-redesign.md)을 따른다.

2026-10-28 후속 피드백: Life 시안의 긴 히어로 설명·중복 하단 요약·아래 이동 버튼을 제거했다. 골드 그라데이션104px 링의 완료 수와64px 남은 숫자로 줄이고 다른 카드의 안내 문장도 축약했다. 상단+는 실제 추가 동작으로 유지한다. 새 시안 PNG와 검증 해시를 갱신하며 앱 적용을 의미하지 않는다.

2026-10-28 [지난 날짜 습관 기록 L-P01](habit-past-record-proposal.md)을 새 화면 제안으로 연결했다. 오늘 목록/더보기/이력에서 날짜별 누락 기록을 추가·수정하며 과거 기록과 오늘 상태, 주간 일수, 반복의 다음 예정일을 구분한다. 앱 구현/실제 화면 등록과는 별개다.

2026-10-28 오늘의 실천 카드 보완: 평면 목록 대신 큰 아이콘·세이지/골드/청록의 습관별 카드,큰 기록값·막대·물방울8개 진행 표시로 다듬었다. 필터를 한 묶음으로 정리하고 지난 기록·44px 독립 조작과 큰 글씨/넓은 폭 배치를 유지한다. 브라우저 시안이며 앱 미적용이다.

2026-10-28 Life 히어로의 시각적 강조를 보완했다. 골드 능선·브론즈 반사·입체 링과 실제 완료 습관만 채워지는 작은 메달을 추가했다. 짧은 수치·104px 링·문장/스크롤버튼 없음·큰 글씨 우선 정책을 유지한다. 이전 수치형 PNG를 비교 보존하며 최신 시안 PNG와 QA를 갱신한다. 앱 미적용이다.

## 네이티브 반영 · 2026-10-29

Life Flow를 실제 앱에 반영했다. [검증 보고](../../reviews/2026-10-28-life-flow/README.md)와 [실제 iPhone·iPad·Duo 양쪽74장](../full-redesign-map/review/life-flow-2026-10-28/index.html)을 따른다. 앞의 시안 단계 설명은 제안 당시 기록이며 시안과 실제 캡처는 별도로 보존한다.

## 러닝 지도와 공유 카드 · 2026-10-29

[다섯 시안의 배치·데이터 계약](running-map-share-proposal.md)과 [테마맵 보존본](../theme-map/themes/dune-running-map-sharing.html)을 추가했다. 실외 실제 경로, 실내 거리, 가상 여정, 경로 미수신을 구분한다. 동시 진행 상세 개편의 공통 상단과 기존 분석을 유지하고 지도·전체 보기·공유 편집만 추가하는 제안이다. 앱 적용·실제 화면 캡처가 아니다.

2026-10-29 [유산소 아틀라스 통합 시안](cardio-atlas-integrated-proposal.md)을 추가했다. 다섯 상세 화면 선택 대신 단일 기본 상세와 공유 스타일, 저니·패스포트의 연결로 통합한다. 이전 비교안은 보존하고 앱 소스/실제 화면 캡처는 변경하지 않았다.

- [L03 습관 템플릿 개편](habit-template-redesign-proposal.md): 검토된 카드 시안의 네이티브 배치·동작 계약.

[WLA01 골드 임팩트 · 종목별 지표 선택](live-activity-size-state-proposal.md) · [보존 시안](../theme-map/themes/dune-live-activity-size-state.html) · 네이티브 구현·검증 진행 중.

- [T04 컨디션 상세 개편](condition-detail-redesign-proposal.md): 링·실측 기여·기간/차트/통계·단일 설명 펼침의 화면별 native 계약.

- [T05 누적 스트레스 상세 개편](cumulative-stress-redesign-proposal.md): 동일 히어로·통합 기간/통계·요인 막대·하나의 계산 펼침.
- [T06 건강 지표 상세 개편](health-metric-detail-redesign-proposal.md):16개 지표의 실제 단위/기능 보존, 통합 추세, 검증된 선택형 비교와 정확한 전후 화면 식별.

2026-10-31 [A02 훈련 준비도 상세 배치·데이터 계약](training-readiness-detail-a02.html)은 원본 다섯 구성 점수/가중치, 모델 상태 심볼, 시간 조정, 5기간 실제 차트와 비-일간 세 원천 근사 이력을 분리한다. 브라우저의 값은 설명용이며 앱 캡처가 아니다. 원본 iPhone 영어/max-AX selector 1개와 iPad 첫 max-AX 사례만 통과했다. iPad 배치는 진행 중이며 일반 글씨 원본과 Duo는 미검증이다.

2026-10-31 [A03 2D 근육 지도 상세 배치 시안](activity-muscle-map-detail-a03.html)은 A04의 비활성 3D 진입을 보존하면서 실제 앞/뒤 SVG 지도·Recovery/Sets 범례·선택 근육·볼륨·회복 정보의 새 위계를 정한다. 실제 iPad 기본 캡처의 종아리 가림을 반영해 regular에서는 회복 히어로를 secondary 첫 항목으로, compact에서는 primary 지도 위로 둔다. 도식의 몸체와 막대는 설명용이며 네이티브 캡처·측정값이 아니다.

2026-10-31 [A05 주간 운동 통계 상세 배치](activity-weekly-stats-detail-a05.html)는 기존 세 기간·현재 다섯 지표·이전 기간 실제 네 비교 행·한 날짜 캡션·세 차트 지표와 운동 종류 분해의 화면별 계약이다. [DUNE 테마 방향](../theme-map/themes/dune-weekly-stats-detail-a05.html)의 수치 자리와 막대는 설명용이며 네이티브 캡처가 아니다.

2026-11-03 [A12 운동 구성 상세](activity-exercise-mix-detail-a12.html)는 실제 4주 유형별·주간·근육·유산소·선택 도넛·전체 빈도와 기존 상태를 보존하는 시안이다. 실제 네이티브 검증은 별도다.

2026-11-03 [A13 근육 상세 팝오버](activity-muscle-detail-popover-a13.html)는 실제 근육 상태·주간 세트·기존 계산 및 운동 추천을 유지하는 배치 제안이다. 시트와 인라인 양쪽 네이티브 검증은 별도다.

- [A14 근육별 피로 설명](activity-fatigue-explanation-a14.html): 실제 계산 값을 보존하는 시트 배치 계약.

2026-11-04 [A16 주간 볼륨 계산 설명 배치](activity-volume-algorithm-a16.html)는 단일 히어로·원래 섹션 아이콘·기록별 보조 근육 세트의 내림 및 최소 1세트·5단계·원래 범례를 보존한다. 정적 시안이며 실제 캡처는 검증 후 연결한다.

2026-11-04 [A17 개인 기록 설명 배치](activity-personal-records-explanation-a17.html)는 기존 트로피·다섯 섹션 아이콘과 중간/큰 시트, 실제 기록 종류 설명을 보존하는 정적 제안이다. 실제 캡처와 분리해 검증 후 연결한다.

- [A18 운동 일관성 설명](activity-consistency-explanation-a18.html): 기존 시트·아이콘을 보존한 구현 기준과 검토 완료된 실제 캡처 비교.

- [A19 운동 구성 설명](activity-exercise-mix-explanation-a19.html): 기존 시트·아이콘을 보존한 구현 기준과 검토 완료된 실제 캡처 비교.

- [A20 추천 장비 설정](activity-recommendation-equipment-a20.html): 기존 SVG·토글·저장을 보존한 네이티브 개편. 4개 기기 상태와 큰 글씨 5/5 검증 및 실제 비교 캡처 검토 완료.

- [A21 보상 설명](activity-reward-explanation-a21.html): 기존 아이콘·시스템 시트와 계산을 보존한 개편. 개편 선택 검사6/6과 원본 iPhone1/1을 각각 검증하고 실제 전후 비교에 연결했다.

H05 구현 검증: iPhone·iPad·Duo 접힘·펼침의 기존 검사 5건과 실제 PNG/AX 18쌍을 확인했다. [실제 화면과 검증 한계](../full-redesign-map/review/h05-body-record-native-2026-11-05/index.html)는 시안과 별도이며 첫 iPad 실패 1건도 보존한다.

- [H09 부상 이력](injury-history-h09.html): 원래 두 상태·기록 필드·행동을 보존하는 배치 제안. 두 상태 fixture의 현재 611d70b1 네 프로필·다섯 사례·열 PNG/AX 쌍은 [실제 검토 갤러리](../full-redesign-map/review/h09-injury-history-native-2026-11-05/index.html)에 있다.

2026-11-05 H10 부상 상세는 [전용 배치](injury-detail-h10.html)와 [DUNE 표현](../theme-map/themes/dune-injury-detail-h10.html)의 원래 부위·심각도·기간 히어로, 한 번의 날짜·메모 배치를 따른다. 아직 실제 앱 검증 전 정적 시안이다.

2026-11-05 H11 부상 통계는 [배치 계약](injury-statistics-h11.html)과 [테마 시안](../theme-map/themes/dune-injury-statistics-h11.html)의 실제 건수·회복일 강조를 따른다. 구현 전 정적 제안이며 계산은 기존 서비스를 유지한다.

2026-11-05 H12 수면 설명 시트는 [배치 계약](sleep-debt-explanation-h12.html)과 [테마 시안](../theme-map/themes/dune-sleep-debt-explanation-h12.html)의 원문·표식·스크롤 보존 기준을 따른다. 정적 제안이며 실제 검증 전이다.

2026-11-05 H13 수면 설명 시트는 [배치 계약](waso-explanation-h13.html)과 [테마 시안](../theme-map/themes/dune-waso-explanation-h13.html)의 원문·표식·스크롤 보존 기준을 따른다. 정적 제안이며 실제 검증 전이다.

2026-11-06 H10: [실제 화면과 출처](../full-redesign-map/review/h10-injury-detail-native-2026-11-06/index.html). 네 기본 프로필과 접힌 Duo 최대 글씨의 관련 검증을 완료했다. 영어·Light 시뮬레이터 범위이며 기존 실패·부분 실행과 P3 메모는 갤러리에 구분했다.

2026-11-06 H11: [실제 화면과 출처](../full-redesign-map/review/h11-injury-statistics-native-2026-11-06/index.html). 네 기본 프로필과 접힌 Duo 최대 글씨의 관련 검증을 완료했다. 영어·Light 시뮬레이터 범위이며 기존 실패·부분 실행과 P3 메모는 갤러리에 구분했다.

2026-11-06 H12: [실제 화면과 출처](../full-redesign-map/review/h12-sleep-debt-explanation-native-2026-11-06/index.html). 네 기본 프로필과 접힌 Duo 최대 글씨의 관련 검증을 완료했다. 영어·Light 시뮬레이터 범위이며 기존 실패·부분 실행과 P3 메모는 갤러리에 구분했다.

2026-11-06 H13: [실제 화면과 출처](../full-redesign-map/review/h13-wake-analysis-explanation-native-2026-11-06/index.html). 네 기본 프로필과 접힌 Duo 최대 글씨의 관련 검증을 완료했다. 영어·Light 시뮬레이터 범위이며 기존 실패·부분 실행과 P3 메모는 갤러리에 구분했다.

2026-11-06 H14: [실제 선택 화면과 출처](../full-redesign-map/review/h14-heart-rate-recovery-explanation-native-2026-11-06/index.html). 영어·Light 네 기본 상태와 접힌 Duo 최대 글씨의 해당 메서드 범위다.

2026-11-06 T17: [실제 선택 화면과 출처](../full-redesign-map/review/t17-health-data-qa-native-2026-11-06/index.html). 영어·Light 네 기본 상태와 접힌 Duo 최대 글씨의 해당 메서드 범위다.

2026-11-06 T18: [실제 선택 화면과 출처](../full-redesign-map/review/t18-pinned-metrics-editor-native-2026-11-06/index.html). 영어·Light 네 기본 상태와 접힌 Duo 최대 글씨의 해당 메서드 범위다.

2026-11-06 L02: [실제 선택 화면·출처](../full-redesign-map/review/l02-habit-form-2026-11-06/index.html). 네 기본 프로필과 접힌 Duo 최대 글씨의 관련 메서드 범위다.

2026-11-06 L04: [실제 선택 화면·출처](../full-redesign-map/review/l04-habit-management-2026-11-06/index.html). 네 기본 프로필과 접힌 Duo 최대 글씨의 관련 메서드 범위다.

2026-11-06 L09: [실제 선택 화면·출처](../full-redesign-map/review/l09-habit-past-record-2026-11-06/index.html). 네 기본 프로필과 접힌 Duo 최대 글씨의 관련 메서드 범위다.

2026-11-06 L05: [실제 선택 화면·출처](../full-redesign-map/review/l05-habit-history-2026-11-06/index.html). 관련 메서드·기기 범위다.

2026-11-06 L06: [실제 선택 화면·출처](../full-redesign-map/review/l06-habit-history-detail-2026-11-06/index.html). 관련 메서드·기기 범위다.

2026-11-06 [Watch 러닝 거리·시간·현재 존 시안](watch-running-zone-proposal.md)을 추가했다. [V1/V2 비교](../theme-map/themes/dune-watch-running-zone.html)는 V2 승인된 브라우저 제안이며 Watch 앱 실제 캡처가 아니다.

2026-12-12 [Watch 세트 휴식 시간 조절](watch-rest-adjustment-proposal.md)은 사용자가 선택한 길게 누르기 방식과 10초 버튼 상시 표시 방식을 함께 보존한다.

2026-11-06 L07: [실제 선택 화면·출처](../full-redesign-map/review/l07-habit-heatmap-2026-11-06/index.html). 관련 메서드·기기 범위다.

2026-12-06 [L10–L13 습관과 다음 날 비교](life-habit-comparison.md)는 L08에서 설정, 결과, 관찰 날짜와 기록 상세로 이어지는 배치 계약이다.

2026-11-06 L08: [실제 선택 화면·출처](../full-redesign-map/review/l08-habit-weekly-report-2026-11-06/index.html). 관련 메서드·기기 범위다.

- [P01 배치 계약](posture-capture-p01.html): 원래 기능·아이콘 보존. native 검증 범위는 전용 실제 갤러리 참조.

- [P02 배치 계약](posture-realtime-p02.html): 원래 기능·아이콘 보존. native 검증 범위는 전용 실제 갤러리 참조.

- [P04 배치 계약](posture-result-p04.html): 원래 기능·아이콘 보존. native 검증 범위는 전용 실제 갤러리 참조.

2026-11-06 P05: 배치·정적 시안과 실제 PNG/AX를 구분하고, iPhone 일반/MAX·iPad 일반 검증과 Duo 현재 캡처 미갱신 범위를 화면별 갤러리에 보존했다.

2026-11-06 P07: 배치·정적 시안과 실제 PNG/AX를 구분하고, iPhone 일반/MAX·iPad 일반 검증과 Duo 현재 캡처 미갱신 범위를 화면별 갤러리에 보존했다.

2026-11-07 S01: native Form/List·원래 아이콘·실제 설정값을 보존하는 배치와 정적 시안. 실제 PNG/AX와 미검증 기기는 화면별 갤러리에 구분한다.

2026-11-07 S02: native Form/List·원래 아이콘·실제 설정값을 보존하는 배치와 정적 시안. 실제 PNG/AX와 미검증 기기는 화면별 갤러리에 구분한다.

2026-11-07 S04: native Form/List·원래 아이콘·실제 설정값을 보존하는 배치와 정적 시안. 실제 PNG/AX와 미검증 기기는 화면별 갤러리에 구분한다.

2026-11-07 S05: 현재 release/feature·원래 아이콘·내비게이션을 보존한 읽기 폭과 MAX 세로 배치. 정적 시안과 실제 PNG/AX 검증을 구분한다.

2026-11-07 S06: 현재 release/feature·원래 아이콘·내비게이션을 보존한 읽기 폭과 MAX 세로 배치. 정적 시안과 실제 PNG/AX 검증을 구분한다.

2026-11-07 W01: 원래 기능·아이콘·실제 데이터 보존과 native 읽기/MAX 배치. 정적 시안과 새 실제 PNG/AX 검증을 구분한다.

2026-11-07 W02: 원래 기능·아이콘·실제 데이터 보존과 native 읽기/MAX 배치. 정적 시안과 새 실제 PNG/AX 검증을 구분한다.

2026-11-07 W03: 원래 기능·아이콘·실제 데이터 보존과 native 읽기/MAX 배치. 정적 시안과 새 실제 PNG/AX 검증을 구분한다.

2026-11-07 W05: 원래 아이콘·운동/세트 동작·고정CTA를 보존한 배치. 시안과 actual PNG/AX·통과/진단/미갱신 범위를 구분한다.

2026-11-07 W06: 원래 아이콘·운동/세트 동작·고정CTA를 보존한 배치. 시안과 actual PNG/AX·통과/진단/미갱신 범위를 구분한다.

2026-11-07 W07: 원래 세트·휴식·RPE 동작을 보존한 배치. 시안과 실제 PNG/AX·검증 범위를 구분한다.

2026-11-07 W08: 원래 세트·휴식·RPE 동작을 보존한 배치. 시안과 실제 PNG/AX·검증 범위를 구분한다.

2026-11-07 W09: 원래 세트·휴식·RPE 동작을 보존한 배치. 시안과 실제 PNG/AX·검증 범위를 구분한다.

2026-11-07 W10: 원래 값·단위·동작을 보존한 큰 글씨 배치. 시안과 새 실제 PNG/AX를 구분한다.

2026-11-07 W27: 원래 값·단위·동작을 보존한 큰 글씨 배치. 시안과 새 실제 PNG/AX를 구분한다.

2026-11-07 W28: 원래 값·단위·동작을 보존한 큰 글씨 배치. 시안과 새 실제 PNG/AX를 구분한다.

2026-11-07 W19: 기존 기능·아이콘·값·기간을 보존한 배치 계약과 새 실제 PNG/AX를 분리한다.

2026-11-07 W20: 기존 기능·아이콘·값·기간을 보존한 배치 계약과 새 실제 PNG/AX를 분리한다.

2026-11-07 W21: 기존 기능·아이콘·값·기간을 보존한 배치 계약과 새 실제 PNG/AX를 분리한다.

2026-11-07 W22: 기존 기능·아이콘·값·기간을 보존한 배치 계약과 새 실제 PNG/AX를 분리한다.

2026-11-07 W16: 기존 기능·아이콘·값·기간을 보존한 배치 계약과 새 실제 PNG/AX를 분리한다.

2026-11-07 W23: 기존 기능·아이콘·값·기간을 보존한 배치 계약과 새 실제 PNG/AX를 분리한다.

2026-11-07 W24: 기존 기능·아이콘·값·기간을 보존한 배치 계약과 새 실제 PNG/AX를 분리한다.

2026-11-07 W33: 정적 배치 계약과 실제 PNG/AX를 구분한다.

2026-11-07 S07: 정적 배치 계약과 실제 PNG/AX를 구분한다.

2026-11-07 W32: 정적 배치 계약과 실제 PNG/AX를 구분한다.

2026-11-14 W34 is the embedded W13 AI state, not a separate route. [Actual positive evidence and failed iPad MAX diagnostics](../full-redesign-map/review/ai-workout-builder-w34-2026-11-14/index.html) remain HELD; two MAX failures are preserved.

2026-11-14 W29: 정적 배치와 새 iPad 일반/MAX 실제 PNG/AX를 구분한다. 기존 2026-11-07 Phone 기록은 날짜를 유지한다.

2026-11-14 W30: 정적 배치와 새 iPad 일반/MAX 실제 PNG/AX를 구분한다. 기존 2026-11-07 Phone 기록은 날짜를 유지한다.

2026-11-14 W12: [`workout-template-list-w12.html`](workout-template-list-w12.html)는 큰 글씨 정적 배치 계약이며 [실제 iPad/Phone 범위 증거](../full-redesign-map/review/workout-template-list-w12-2026-11-14/index.html)와 구분한다.

2026-11-14 W25: 정적 배치와 새 iPad/Phone 일반·MAX 실제 PNG/AX를 구분한다. 2026-11-07 보류 기록의 날짜를 보존한다.

2026-11-14 W04: 정적 배치와 새 iPad 일반·MAX 실제 PNG/AX를 구분한다. Phone은 2026-11-07 기록을 보존한다.

2026-11-14 W11: [`share-image-w11.html`](share-image-w11.html)는 정적 배치 계약이며 [실제 Phone/iPad 범위 증거](../full-redesign-map/review/share-image-w11-2026-11-14/index.html)와 구분한다.

2026-11-14 W15: [`weekly-workout-plan-w15.html`](weekly-workout-plan-w15.html)는 정적 배치 계약이며 [실제 기기 범위 증거](../full-redesign-map/review/weekly-workout-plan-w15-2026-11-14/index.html)와 구분한다.

2026-11-14 W26 운동 이력은 Phone/iPad 일반·MAX의 새 실제 캡처와 AX를 [검증 갤러리](../full-redesign-map/review/exercise-history-w26-2026-11-14/index.html)에 연결했다. Duo 원본은 갱신하지 않았다.

2026-11-14 W31: [`all-sets-done-w31.html`](all-sets-done-w31.html)는 정적 배치 계약이며 [실제 Phone 범위 증거](../full-redesign-map/review/all-sets-done-w31-2026-11-14/index.html)와 구분한다. iPad 일반·MAX 검증.


2026-11-14 [P03 일반/MAX 4개 기기 실제 검증](../full-redesign-map/review/posture-exercise-picker-p03-2026-11-14/index.html). 혼합 배치와 과거 실패는 해당 갤러리에 보존한다.

2026-11-14 P08: [자세 비교 배치 계약](posture-comparison-p08.html)과 [Phone/iPad/Duo 실제 PNG·AX](../full-redesign-map/review/posture-comparison-p08-2026-11-14/index.html)를 연결한다. P05 More 메뉴의 영향을 함께 기록하고 기존 11월 6일 리뷰를 보존한다.

2026-11-14 W13: [템플릿 편집·W34 내장 AI 정적 배치](template-form-w13.html)와 새 실제 캡처를 구분한다. 2026-11-07 보류 리뷰 원본을 보존하며 현재 Phone/iPad 일반·MAX 검증은 진행 중이다.

2026-11-14 W14: [템플릿 운동 선택 정적 배치](template-exercise-picker-w14.html)와 새 실제 캡처를 구분한다. 2026-11-07 보류 리뷰 원본을 보존하며 현재 Phone/iPad 일반·MAX 검증은 진행 중이다.


2026-11-14 [H08 실제 증거와 남은DuoMAX](../full-redesign-map/review/injury-record-form-h08-2026-11-14/index.html). 과거실패는 보존하며 대기범위를 통과로 표시하지 않는다.

2026-11-14 S03: [`exercise-default-edit-s03.html`](exercise-default-edit-s03.html)는 정적 배치 계약이며 [실제 Phone·iPad 범위 증거](../full-redesign-map/review/exercise-default-edit-s03-2026-11-14/index.html)와 구분한다. iPad 일반·MAX 검증.


2026-11-03 후속 아이콘 요청은 선의 무게·비율·테마 키컬러·연결·레이어로 새50개21–70을 탐색한다. [대시보드](../theme-map/themes/dune-icon-development.html)와 [Apple·Dribbble 조사](../theme-map/themes/assets/dune-icon-development/v3/research.md)를 연결하며 기존20개 이력을 유지한다.

2026-11-03 [DUNE 아이콘 발전 과정](../theme-map/themes/dune-icon-development.html)을 추가했다. 원형 계승 10개·꽉 찬 형태 10개, App Store 레퍼런스 6개, 홈 화면 목업과 후보·메모를 비교한다. [배치·기록 계약](app-icon-development.md)을 따르며 실제 앱·기기 캡처와 구분한다.

2026-11-03 아이콘4차: [8방향 발전24안](../theme-map/themes/dune-icon-development.html)을 최신 탐색으로 연결했다. 출발 시안·현재 앱 아이콘 비교와 방향별 비교판을 제공한다. 이전70개와 후보·메모 이력은 유지하며, 관심 표현은 최종안 승인으로 취급하지 않는다.

2026-11-03 5차: 사용자가 선택한86·87·84·81·82·80·75·74·71의 색상 통일 테스트를95–103으로 추가했다. 투톤 허용을 반영해 골드·앰버와 차콜을 공통 기준으로 쓴다. 원래 형태·크기·재질 보존을 목표로 하는 AI 편집이며 픽셀 단위 기하 일치는 보장하지 않는다. 이전94개와 후보·메모를 유지하고, 전용 브랜치 `codex/dune-icon-two-tone-study`에서 작업한다. 최종안 승인·앱 적용은 아니다. [배치·발전 기록](app-icon-development.md)을 따른다.

2026-11-03 6차 교정: 사용자가 말한 투톤은 같은 골드의 명도차로 한정하는 뜻이 아니라 서로 다른 컬러도 사용 가능하다는 뜻이다. 같은9개86·87·84·81·82·80·75·74·71을 골드×시안 조합104–112로 다시 비교한다. 이전95–103은 assistant의 명도차 해석 실험으로 구분해 보존한다. 전용 브랜치는 `codex/dune-icon-two-tone-study`이며 최종 팔레트 승인·앱 적용은 아니다.

2026-11-16 [아이콘 설정·시작 화면 배치](../layout-map/app-icon-settings.md): 사용자 선택82·71·87, 기본82/P04와 나머지테마 자동색을 네이티브에 연결한다. 기존 웹 시안·112개 이력은 보존하고 실제 기기 캡처 검증을 별도 기록한다.

2026-12-13 [H17·H18 지난밤 수면과 오늘 밤 계획](night-sleep-flow-h17-h18.md)은 Wellness 진입, 시간축, 알림과 편집 상태의 배치 기준을 정한다.


2026-12-20 [기간 한정 미션·연도별 배지 컬렉션](seasonal-missions-proposal.html): DUNE 라이트/다크, 예고·진행·기록 확인·달성·종료, 2027/2026 합성 컬렉션과 독립 메달 13종. Life/Today/Activity/Watch 진입 흐름을 조작하는 미적용 시안이며 실제 앱 캡처·테마 방향 변경과 구분한다. 원화와 카탈로그는 `assets/seasonal-missions/`에 보존한다.

2026-12-20 연도 에디션 교정: [2026/2027 비교](seasonal-missions-proposal.html#annualCompare)는 같은 기념일 13쌍의 실루엣·프레임·재질·중앙 모티프가 다른 독립 작품이다. 2027 원안은 보존하고 2026 빛의 정원은 실제 운영 이력이 없는 가상 과거 에디션으로 구분한다.

2026-12-20 [세계·국가별 통합 컬렉션](regional-missions-proposal.html): 세계 13종과 국가·지역 42곳의 연구 후보 59종을 구분하는 iPhone 탐색 시안. 관심 국가·검색·대륙·상태·연도·국가 상세·미션·획득 흐름을 제공한다. 2026 국가별은 아트 미제작 보관함으로 표시하며 2027 아트를 복제하지 않는다. 기존 2026/2027 세계 에디션을 보존한다. 실제 앱 미적용.

2026-12-21 운동·기구 심볼을 공유 카탈로그로 통합했다. W02에는 운동 동작 심볼을 선행 아이콘으로 배치하고 W01·W03·W05·W06 및 Watch H01–H03의 기존 운동 아이콘 위치에 운동 ID 기반 심볼을 적용한다. 기구 설명과 선택 목록은 기구 심볼을 사용한다. [W02 배치 기준](exercise-picker-w02.html) · [Watch 홈 배치](watch-home-scroll.html) · [실제 화면](../phone-design-map/actual/index.html).
