# 종목 메모와 운동 회고 검증 기록

승인 경로는 `reflection`, 브랜치는 `codex/bevel-workout-notes`, 시작 기준은 `5aec30d8192e397254c060afd546e13129fa0f70`이다. 최종 앱 소스 변경은 `3f3b5e36f`이다. 가상 운동만 사용했다.

## 실행 결과

| 검증 | 관측 | 증거 |
|---|---|---|
| SwiftData, 백업, 재연결, 페이로드 | 7개 suite에서 60건 중 59건 통과. 두 신규 엔터티의 가상 행이 없어 실패한 백업 fixture를 보완하고 해당 suite 25/25 통과. 고유 60건을 확인했다. | 작업 폴더의 `.xcodebuild/workout-notes-unit-suites.log`, `workout-notes-backup-final.log` |
| iPhone W15 | 계획 종목 메모 저장·재진입 및 이전 3세트의 중량·횟수 표시 통과. 계획 루틴의 준비 화면 연결도 통과했다. 이후 메모 조회를 렌더당 한 번으로 줄인 변경은 구문 검사만 수행했다. | `workout-notes-iphone-ui-controls.log`, `workout-notes-iphone-ui-three.log` |
| iPhone W28 | 가상 Watch 기록이 늦게 도착할 때 작성 중 초안 복원, 건너뛰기, 제출, 수신 후 해당 운동 회고 표시와 재실행을 확인했다. | `workout-notes-iphone-ui-controls.log` |
| iPhone W05·W06 | 준비 화면에서 메모 편집·저장 확인. W10 저장 후 다음 운동 W06 재진입은 미검증이다. | 실제 디자인맵과 각 화면의 접근성 덤프 |
| iPhone W10·W27 | 두 시나리오 모두 마지막 세트를 완료한 뒤 실제로 뜬 `All Sets Done` 시트에서 테스트가 가려진 버튼을 기다렸다. `ba32fab19`에서 시트의 `Finish Workout`을 누르도록 수정했다. 이후 재검증은 실행 전 잠금 대기에서 종료됐다. 완료 화면의 저장·건너뛰기 및 기록 조회를 통과로 집계하지 않았다. | `workout-notes-iphone-ui-three.log`, 작업 폴더의 `.codex-checks/iphone-three/` |
| Apple Watch Series 12 46mm | 가상 스쿼트에서 세트를 시작하고 메모를 열어 마지막 문장까지 스크롤. 단일 UI 테스트 1/1 통과. | `workout-notes-watch-ui-recent.log`, 미리보기와 스크롤 후 PNG |
| iPad·Duo | iPad Pro 13-inch (M5) 및 Duo의 27.2 원본이 사용 가능함을 읽기 전용으로 확인했다. 저장소 공용 잠금 경합이 반복되어 전용 clone의 UI와 Duo 안팎 화면은 미검증이다. | 이 기기들의 새 캡처는 없다. |
| 실제 iPhone↔Watch 전송 | 기본 라이브러리가 40,000바이트 inline 기준을 초과해 파일 전송을 사용한다. Simulator에서는 해당 API의 기기 간 전달을 확인할 수 없다. Watch fixture와 iPhone 모의 수신은 각각 별도 검증이다. | [Apple의 파일 전송 문서](https://developer.apple.com/documentation/watchconnectivity/wcsession/transferfile%28_%3Ametadata%3A%29) |
| CloudKit | 앱의 주 SwiftData 저장소는 iPhone·Watch 모두 로컬 구성이며, 기존 V20 저장소의 V21 열기와 백업 복원을 확인했다. 운영 iCloud 수신은 검증하지 않았다. | [마이그레이션 테스트](../../DUNETests/AppMigrationPlanTests.swift), [백업 복원 테스트](../../DUNETests/AppOwnedBackupTests.swift) |

[실제 화면 17장 및 iPhone 접근성 덤프 15개](../design/phone-design-map/actual/workout-notes-2026-12-05/index.html) · [설계 맵](../design/layout-map/workout-notes.md) · [구현 계획](../plans/2026-12-05-workout-notes.md) · [데이터 설계](../solutions/architecture/2026-12-05-workout-notes.md)

## 재개 조건

마지막 두 iPhone 실행은 각각 저장소 잠금을 600초, 60초 동안 얻지 못해 종료 코드 2로 끝났다. 중간에 실제 해제를 확인했으나 두 번째 실행 전에 다른 실행이 점유했다. 소유 시뮬레이터와 저장소 잠금을 유지하며 독점 실행이 가능한 시간에 W10·W27의 두 selector와 최종 W15 조회, iPad·Duo 기기별 실측을 확인해야 한다. 물리 기기의 파일 전송 검증은 별도 범위다. 실제 UI 게이트와 원격 게시가 보류되어 PR과 머지는 없다.

## 변경 확인 가이드

| 화면 | 경로와 기대 결과 |
|---|---|
| 다음 운동 준비 | Activity → 주간 계획 → 종목에서 기구 설정을 입력하고 다시 연다. 같은 종목의 메모와 직전 세트가 보인다. 다른 종목에 같은 메모가 나타나지 않는다. |
| 세트 중 Watch | 해당 종목의 세트를 시작하고 메모 행을 누른다. 긴 메모는 마지막 줄까지 스크롤할 수 있다. |
| 완료·운동 기록 | 마지막 세트 → 운동 종료 → 종목 메모와 오늘 회고를 각각 입력하고 저장한다. 방금 저장한 기록에는 두 내용이 구분되고, 다음번 운동 준비에는 종목 메모가 보인다. |
| 회고 건너뛰기 | 완료 화면에서 종목 메모만 입력하고 회고를 건너뛴다. 운동 기록과 종목 메모가 남고 회고는 비어 있어야 한다. |
| Watch 기록 대기 | 연결할 기록이 도착하기 전에 회고를 쓰고 앱을 다시 연다. 제출한 회고는 같은 운동 ID의 기록이 도착하면 연결되고, 이미 다른 회고가 있으면 두 값을 보존한다. |
