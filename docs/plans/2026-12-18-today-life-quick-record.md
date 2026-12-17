---
topic: Today에서 Life 빠른 기록
date: 2026-12-18
status: implemented
confidence: high
related_solutions:
  - ../solutions/architecture/2026-10-14-ios27-app-intents-swiftdata-routing.md
related_brainstorms: []
---

# Today에서 Life 빠른 기록

## 배경과 요구사항

사용자가 실제 화면 기반 시안을 검토한 뒤 `$run`으로 구현을 요청했다. Today의 기존 빠른 행동 행에 Life에 고정한 수동 습관을 같은 재질로 연결한다. 과거 화면에서는 선택일과 복귀 행동 바로 아래에 배치한다. 기존 체크·횟수·시간 입력을 재사용해 처음 저장, 합계 수정, 미기록, 취소, 재시도 및 저장 직후 같은 기록 재진입을 제공한다. 고정 관리의 주인은 Life다. 섭취, Apple 건강 쓰기, 다른 기기 수신, Today 인사이트, Watch는 이번 연결 범위 밖이다. [레이아웃과 상태 계약](../design/layout-map/life-quick-record-t03-l01.md)

## 접근

| 방식 | 판단 |
|---|---|
| Today 위의 기존 시트 | 현재 탭과 스크롤을 보존한다. 습관 ID와 표시일을 함께 전달하고, Life 편집으로 명시적으로 이동할 때만 탭을 전환한다. |
| 일반 Life 체크리스트 라우트 | 현재 라우트에 습관과 날짜가 없고 Today 복귀 시 문맥 손실이 생길 수 있다. 고정 편집에만 Life 탭 라우팅을 추가한다. |
| 새 입력 양식과 저장 모델 | 기존 날짜·종류·치환 계약을 중복하므로 채택하지 않는다. |

`LifeJournalSection`의 고정 설정과 적격성 확인을 공유한다. `LifeQuickRecordSheet`에서 날짜별 기존 상태를 기준으로 절대 합계를 만든다. 재요청 시 같은 합계를 사용하고, 편집 중 같은 날의 실제 값이 바뀌면 다시 읽도록 한다. SwiftData 모델 치환과 저장은 같은 메인 액터에서 수행한다. 기존 대기 변경을 먼저 저장하고 새 치환이 실패하면 이번 입력만 롤백한다. 저장 성공 뒤에만 원래 화면에 실제 저장일·습관·결과와 기록 열기 행동을 표시한다. [SwiftData ModelContext](https://developer.apple.com/documentation/swiftdata/modelcontext)

## 영향 파일

| 경로 | 범위 |
|---|---|
| `DashboardView`, `TodayHistoryView`, `QuickActionsRow` | 일반·빈 Today, 선택일 헤더, 기존 체중·수면 소비자 |
| `TodayLifeQuickActions`, `LifeQuickRecordSheet`, `LifeJournalSection`, `LifeView`, `ContentView` | 날짜별 직접 시트, 고정 편집 라우팅, 저장·실패·재조회 |
| `Shared/Resources/Localizable.xcstrings` | 한국어·영어·일본어 문구와 보간 |
| `DUNETests`, `DUNEUITests` | 실제 저장과 실패 롤백, 과거 날짜·고정 생명주기·기존 진입 검증 |
| `docs/design/layout-map`, `docs/design/phone-design-map` | 승인안, 실제 변경 화면과 출처 |
| `docs/releases` 또는 구현 기록 | 새 기능 공지 여부와 시작 경로 |

## 단계와 게이트

1. 고정 ID와 적격성, 날짜·기존 값·쓰기 결과를 공유한다. 단위 검사에서 재시도·삭제 표식·이전 날짜를 확인한다.
2. Today 행과 과거 조회일 헤더, Life 고정 시트를 연결한다. VoiceOver에서 습관·날짜·값을 읽고 큰 글씨는 세로 재배치한다.
3. 기존 빠른 기록 UI와 새 Today 진입을 합성 자료로 검사한다. 기존 체중·수면 버튼은 시그니처와 액션을 보존한다. iPhone, iPad, Duo 접힘·펼침의 영향 화면만 실제 캡처해 디자인맵에 넣는다.
4. 리뷰·해결·문서화 후 실제 UI 게이트와 원격 검사를 확인한 작업 브랜치 head만 일반 머지한다.

## 위험과 엣지 케이스

| 케이스 | 처리 |
|---|---|
| 과거 조회 중, 자정, 습관 시작 전 | 탭 시점의 일자를 고정한다. 시작 전과 미래는 막고 사용자의 명시적인 폼 날짜 변경만 반영한다. |
| 보관/자동/간격형, 고정 후보 없음 | 동일 규칙으로 걸러낸다. 빈 경우 Life 고정 편집, 적격 습관 자체가 없으면 Life 새 습관으로 이어진다. |
| 중복 표시, 재시도, 외부 변경 | 시트는 한 번에 하나다. 현재 총량과 상태가 바뀌었는지 확인하고 저장 성공 뒤에만 알린다. |
| 저장 실패, 기존 미저장 편집 | 영속 저장 성공 전에 성공 문구를 띄우지 않는다. 실패 후 입력을 유지하고 치환 변경만 롤백한다. |
| 날짜 없음과 저장된 미실천 | 명시적 안 함과 미기록 삭제 표식을 기존 해석으로 구분한다. |

## 테스트 전략

`LifeLogReplacementTests` 및 대상 저장 검사를 실행한다. iOS UI는 Today 빠른 기록의 과거 선택일·취소·저장 뒤 재진입과 기존 Life 저널을 선택한다. 전용 기기 실행·접근성 트리·PNG를 기록하고 전체 회귀는 원격 CI의 기존 정책을 따른다. 새로운 복사 문구는 수동 추출 상태와 Xcode 빌드 전후 카탈로그를 점검한다.

## 판단

`LifeLogReplacementTests` 31개와 네이티브 UI 11개를 통과했다. iPhone은 7개, iPad는 2개, Duo는 접힘·펼침 각각 1개를 실행했다. iPhone·iPad에서 과거 30분을 35분으로 수정하고 같은 날짜를 다시 열었다. Duo에서는 한국어 빠른 기록을 저장하고 다시 열었으며 실행 전후 활성 화면을 확인했다. [실제 화면과 테스트 출처](../design/phone-design-map/actual/today-life-quick-record-2026-12-18/index.html)

공지 대상이다. Life에서 수동 습관을 고정한 뒤 Today에서 해당 습관 버튼으로 시작한다. 공지 자료에는 구현한 앱의 실제 캡처를 사용한다. [저장·검증·공지 기록](../solutions/architecture/2026-12-18-today-life-quick-record.md)
