---
tags: [design, theme, ios, visual-direction]
date: 2026-10-17
category: plan
status: complete
---

# DUNE 테마 앱 적용 맵

## 2026-12-01 · 두 항해 테마 추가

Crimson Wake (`crimsonWake`, 붉은 항적)와 The Quiet Hand (`quietHand`, 정적을 가르는 손)는 기존 아홉 선택값과 별도로 저장되는 테마 식별자다. [두 방향의 원화 연구](themes/pressure-line-direction.html)는 브라우저 시안으로 보존하고, [11개 비교](themes/artist-editions.html)에서 밝음·어두움 네 탭과 공통 상세의 표현을 볼 수 있다. 두 테마는 [화면 배치 계약](../layout-map/maritime-theme-editions.md)에 따라 제목 뒤의 정지 원화와 한 번만 재생되는 무음 장면을 사용한다. 의미를 가진 건강 상태색과 값·조작의 가독성은 테마 장식보다 우선한다.

[실제 캡처 등록 상태](../phone-design-map/actual/maritime-theme-2026-12-01/index.html)는 기기·화면·밝기별 원본과 검사 결과를 추적한다. iPhone S01 선택·재진입 라이트·다크, T03·T04 라이트·다크와 A01·H01·L01 라이트, iPad S01·T03·T04·A01·H01·L01 라이트, Watch Home·All Exercises·Workout의 네이티브 화면을 출처별로 등록했다. Duo 접힘의 활성 LCD와 펼침의 활성 LCD-1 라이트 여섯 화면씩도 등록했다. iPhone 다크 A01·H01·L01은 캡처 대기다. A02·W28·H02·T06·L08 등 다른 상세는 공용 배경 렌더러 적용 대상이지만 이 갤러리에서 개별 화면을 촬영한 것은 아니다. 브라우저 시안 및 기존 아홉 테마의 PNG를 새 테마의 네이티브 증거로 취급하지 않는다.

## 2026-11-19 · 아홉 작가 테마

iOS 설정에서 Dune, Ocean, Forest, Sakura, Arctic, Solar, Contour, Water Lilies, Pâtisserie를 선택한다. 각 테마는 팔레트 JSON, 정지 원화 JPG와 무음 반복 MP4를 앱 번들에서 읽는다. Today·Activity·Wellness·Life는 네이티브 제목 뒤에 원화를 그린다. Forest와 Ocean의 기존 카드 장식 영역은 새 원화를 사용할 때 본문 폭으로 돌아간다. [아홉 작가 테마 방향 시안](themes/artist-editions.html)

일반 상세는 짧은 그림 배경을 사용한다. 대표 경로는 컨디션 T04, 운동 준비도 A02, 가져온 운동 기록 W28, 웰니스 점수 H02, 관측 수면 T06, 습관 주간 보고서 L08이다. 설정 미리보기와 시트는 정지 원화를 사용한다. 공용 시트 배경은 일반 상세와 같은 세로 음영으로 제목부터 본문까지 이어진다. 화면 이탈, 앱 비활성화, 동작 줄이기, 저전력 모드에서는 영상 재생을 중단한다. [화면 배치 계약](../layout-map/README.md)

점수판의 밝은 링과 어두운 표면은 테마 팔레트에서 가져온다. 건강 상태색과 축·기간·수치는 각 화면의 데이터 표현을 따른다. Watch는 공유 테마 색을 기본 배경과 운동 카드 윤곽에 쓰고, Pâtisserie는 옅은 하이라이트와 그림자로 배경을 표현한다. [공용 적용 구조](../../solutions/architecture/2026-11-19-artist-theme-native-rollout.md)

## 2026-10-17 · 7개 테마 적용 이력

이 문서는 2026-10-17 당시 기존 7개 앱 테마의 적용 기록이다. 8개 시안 전체와 WATER LILIES 신규 테마화를 포함한 다음 구현 목표는 [전체 디자인 개편 맵](../full-redesign-map/index.html)에서 추적한다.

[테마 방향 시안](index.html)과 [4탭 레이아웃 기준맵](../layout-map/index.html)을 함께 읽는다. 이 문서는 기존 7개 앱 테마를 네 루트 화면에 적용할 때 시안의 요소가 맡는 역할을 고정한다. 당시 WATER LILIES는 시안으로만 보존했다. 시안의 샘플 점수·문구는 건강 데이터가 아니다.

### 공통 화면 계약

| 층 | Today | Activity | Wellness | Life |
|---|---|---|---|---|
| 상단 장면 | 테마의 주 모티프, 상태 카드 뒤에서 시작 | 같은 모티프, 운동 리듬에 맞춰 다소 강하게 | 같은 모티프, 수면·신체 지표를 읽도록 낮게 | 같은 모티프, 습관 목록을 읽도록 가장 낮게 |
| 첫 카드 | 현재 컨디션 | 훈련 준비도 | 현재 웰니스 | 오늘 습관 진행 |
| 값과 그래프 | 링은 상태, 시간 그래프는 변화 | 링은 상태, 운동 통계는 실데이터 | 링은 상태, 수면·신체 그래프는 실데이터 | 진행 링은 습관 완료율, 활동 통계는 실데이터 |
| 행동 | 운동으로 이동 | 운동 시작 | 신체 기록 | 습관 실행·추가 |

카드 순서·값·축·행동 목적지는 테마 전환으로 바뀌지 않는다. 장면과 링 광택은 본문·실데이터 그래프·터치 영역을 가리지 않는다. 건강 상태를 나타내는 링 호는 상태색을 유지하고, 테마의 빛은 호 위의 작은 광택과 카드 표면에만 사용한다. `Reduce Motion`에서는 장면과 광택을 정지시켜도 값·상태·행동은 그대로 보인다.

히어로의 점수 단위, 상태 설명, 기준 대비 수치, 상세 행동과 7일 추세선에는 테마 장식용 연색을 쓰지 않는다. 밝은 카드에서는 짙은 중성 텍스트·데이터 선, 어두운 카드에서는 밝은 중성 텍스트·데이터 선을 사용한다. 테마 고유색은 카드 표면·링 광택·작은 아이콘에 남긴다. 특히 SAKURA의 분홍 표면과 CONTOUR의 불투명 표면에서 숫자·추세선·행동 문구를 실제 화면으로 확인한다.

Today의 첫 카드는 밝은 모드에서도 어두운 표면을 유지한다. SAKURA·CONTOUR·WATER LILIES의 이 카드에는 밝은 모드의 짙은 강조색 대신 카드용 밝은 링·상태 제목·추세선을 사용하고, 바깥 밝은 화면의 버튼 강조색은 유지한다. [수정 후 iPhone·iPad 실제 화면](../full-redesign-map/review/hero-dark-surface-contrast-2026-10-19/README.md)에서 확인한다.

앱의 `*Sand` 색상 asset은 점수 단위·차트 눈금·보조 설명에도 쓰이는 글자색이다. 밝은 화면의 연한 시안색을 그대로 옮기지 않고 짙은 계열로 조정해 보통 글자 대비 4.5:1 이상을 목표로 한다. 어두운 화면과 Watch에서는 밝은 계열을 쓴다. 원본 시안의 꽃·포말·능선 색은 별도 장면 색으로 보존한다.

### 테마별 표현 계약

| 테마 | 배경 장면과 운동 | 링 광택·그래프 분리 |
|---|---|---|
| [DUNE](themes/dune-design-direction.html) | 먼 모래 능선과 가까운 능선이 다른 속도로 흐름 | 따뜻한 금빛 광택; 데이터 선은 능선보다 선명함 |
| [OCEAN](themes/ocean-cool-direction.html) | 역방향 해류 위 쪽빛 너울과 갈라진 흰 포말. Today 상단, Activity·Wellness·Life 카드 오른쪽 아래 | 밝은 물빛 광택; 포말은 축·값 위로 오지 않음 |
| [FOREST](themes/forest-green-direction.html) | 굵은 줄기는 고정하고 솔잎 끝과 잔가지만 작게 흔들림. 24초 동안 앞안개가 먼저 걷히고 골안개가 뒤따라 옅어졌다 다시 차오름 | 금빛 광택; 숲의 초록을 좋은 상태색으로 오해하지 않음 |
| [SAKURA](themes/sakura-calm-direction.html) | 가지와 꽃 군집은 장면, 소수 꽃잎만 느리게 이동 | 옅은 장밋빛 광택; 밝은 배경에서 데이터 대비 유지 |
| [ARCTIC](themes/arctic-dawn-direction.html) | 고정된 밤하늘 위에서 오로라 띠만 이동 | 얼음빛 광택; 그래프와 글자는 정지 |
| [SOLAR](themes/solar-pop-direction.html) | 태양 코어는 고정, 외곽 빛 궤적만 느리게 움직임 | 따뜻한 빛 광택; 값이 변하는 듯한 점멸 금지 |
| [CONTOUR](themes/contour-atlas-direction.html) | 굵은 기준선과 얇은 등고선이 천천히 호흡 | 석회빛 광택; 데이터 선·축과 지형선을 구별 |

| [붉은 호흡](themes/red-breath-direction.html) | 결승선 리본, 바벨 원판, 벽을 보수하는 밴드, 계단의 주홍 페인트가 해당 탭에서 반복 재생. 상세·시트에는 탭 원화의 정지 프레임 | 링의 건강 상태색과 그래프의 데이터 색을 유지. WidgetKit과 Watch에는 정지 원화, 운동 중에는 운동 지표와 얇은 테마 테두리 |

### 구현과 검증 연결

- 장면: `TabWaveBackground`의 7개 기존 분기와 각 테마 배경 컴포넌트.
- 상태 링: 4탭 히어로가 `TabHeroScoreRing`의 Today 기준 지름·획·숫자 계층을 공유한다. Life는 같은 링에 오늘 완료한 습관 수/대상 수를 표시한다.
- 비교: 테마별 밝음·어두움, `Reduce Motion`, 작은 iPhone과 iPad·Duo의 상단 가독성을 확인한다. 변경된 앱 화면은 [실제 화면 디자인맵](../phone-design-map/actual/index.html)에 새 캡처와 출처를 기록한다.

### 적용 확인

- 기존 7개 테마의 Today를 밝음·어두움으로 각각 확인했다. SAKURA와 CONTOUR는 Activity·Wellness·Life까지 밝음·어두움으로 교차 확인했다. 이 확인은 화면의 표현과 가독성에 관한 것으로, 모든 테마·탭 조합의 자동화 검증을 뜻하지 않는다.
- DUNE 기본 테마의 Today·Activity·Wellness 변경 화면은 일반 iPhone, iPad, Duo 접힘·펼침에서 새로 캡처하여 [실제 화면 디자인맵](../phone-design-map/actual/index.html)에 반영했다.
- 변경된 화면의 타깃 UI 테스트는 네 기기 형태에서 각 3건씩 통과했다. 작은 링 광택의 움직임은 시스템의 동작 줄이기 설정과 장면 활성 상태를 따른다.
