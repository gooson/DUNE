---
topic: Body age estimate evidence
date: 2026-12-16
status: implemented
confidence: high
related_solutions: [2026-12-13-body-age-beta-record-evidence, 2026-12-13-body-age-physiology-and-mac]
---

# 신체 나이 Beta 계산 근거

## 배경과 범위

Wellness H01과 H15에서 같은 DUNE 추정값·만 나이·완료된 14일과 실제 사용 지표의 관측일을 읽는다. H15 일반 기록 범위는 완료된 28일이다. 기존 계산식, 부분 산출 플래그, 수동 나이 입력과 H15 시트를 재사용한다.

## 구현 단계와 영향 파일

1. `WellnessRecordCoverage`와 `WellnessRecordCoverageLoader`가 계산에 사용한 날짜와 지표별 조회 결과를 메모리에서 함께 전달한다. 명시적으로 반환된 이력 경계와 쿼리 실패를 기록하며, Zone 입력의 가중 분·대체 운동 분·확인 가능한 실측을 같은 계산에서 읽는다. 추가 정보는 미러나 디스크 데이터에 저장하지 않는다.
2. `WellnessView` 및 `WellnessRecordCoverageView`에서 복귀 시 새 의료 데이터 읽기 전에 기존 표시를 비우고, 시트는 공유 세션을 관찰한다. 요약에서 사용일과 미반영 상태를 읽고, 시트에서 실제 사용값·읽기 상태·환산법을 확인한다. 기존 xcstrings에 지원 언어를 등록한다.
3. 기존 레이아웃 맵 H01/H15 및 통합 실제 화면 맵을 갱신한다. 합성 앱 캡처만 새 증거로 등록한다. iPhone/iPad/Duo 접힘·펼침이 영향 대상이다. Watch는 이 경로를 소비하지 않는다. Mac 미러는 공용 시트를 사용하지만 확정 가능한 수신 데이터만 보여준다.

## 위험과 경계 사례

- 부분 산출은 기존 기준을 따른다. 유효 연령과 안정 시 심박수 또는 수면 중 하나 이상이면 전체 14일 기록이 없어도 산출할 수 있다.
- 제한 경계가 올라오면 해당 조회에 사용한다. 빈 결과만으로 읽기 권한 상태를 판단하지 않는다. 구형 미러에는 실측 구성 정보가 없을 수 있다. [HealthKit 읽기 권한](https://developer.apple.com/documentation/healthkit/authorizing-access-to-health-data)
- 조회 세대가 달라지면 이전 결과를 폐기한다. 현재 계산에 쓰인 기간과 실제 관측일을 표시한다. 이전 기간의 동일 입력 증거를 보존한 스냅샷이 없으므로 현재 관측 구성과 비교 가능 조건을 설명한다.
- 다음 릴리스 공지 검토 대상은 기존 Beta의 계산 근거 개선이다. 시작 경로는 Wellness → 신체 나이 → 계산 방법과 근거다. 실제 캡처가 확보되면 공지 근거로 사용한다.

## 검증 전략

- `WellnessRecordCoverageTests`에서 기본 산출, 부분·부족, 입력 분리, 실패와 제한 상태, 세션 세대 폐기를 표적으로 확인한다.
- `WellnessRecordCoverageUITests`의 기존 진입·상세·시트 테스트를 확장한다. 정상·부분·부족·조회 실패·이력 제한의 합성 데이터를 사용한다.
- 같은 워크트리의 소유 백그라운드 기기에서 한 번에 하나씩 실행한다. 실제 UI의 H01, H15, 계산 방법 시트 캡처를 수집하며 Duo 자세는 조회와 이미지로 확인한다. Unit/UI의 빌드 증거를 재사용하고 카탈로그 포맷·manual을 변경 전후와 빌드 후 확인한다.

## 검증 결과

최종 앱 소스에서 단위 테스트 16건과 범위 내 실제 UI 검사 10건이 통과했다. 기기별 화면과 원본 출처는 [통합 실제 화면 디자인맵](../design/phone-design-map/actual/wellness-body-age-evidence-2026-12-16/index.html)에 연결했다. 권한 축소 후 이전 읽기를 폐기하는 동작은 합성 단위 테스트에서 검증했다.
