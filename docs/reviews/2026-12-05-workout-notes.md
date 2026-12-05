# 종목 메모와 운동 회고 검증 기록

승인 경로는 `reflection`, 브랜치는 `codex/bevel-workout-notes`이다. 작업은 `5aec30d8192e397254c060afd546e13129fa0f70`에서 시작했고, 후속 검증을 위해 `899d5c9e8916ac38590db03faac023c429d15a9f`의 운동 달력까지 main을 반영했다. 합성 운동만 사용했다.

## 실행 결과

| 검증 | 관측 | 증거 |
|---|---|---|
| SwiftData, 백업, 재연결, 페이로드 | 7개 suite에서 60건 중 59건 통과. 두 신규 엔터티의 가상 행이 없어 실패한 백업 fixture를 보완하고 해당 suite 25/25 통과. 고유 60건을 확인했다. | `.xcodebuild/workout-notes-unit-suites.log`, `workout-notes-backup-final.log` |
| iPhone W05·W06·W10·W27 | 저장과 건너뛰기 2/2 통과. 완료 결과, 기록 다시 열기, 회고 수정, 다음 운동 준비에서 종목 메모만 표시되는 경로를 확인했다. | `workout-notes-iphone-history.log` |
| iPhone W15·W28 | 계획 종목 메모·직전 세트·루틴 준비와 지연 수신 후 회고 연결 3건 통과. | `workout-notes-iphone-merge.log` |
| iPad W05·W06·W10·W15·W27·W28 | 회고 건너뛰기와 기록 재열기 1건 통과. 알림 카드 터치 영역과 템플릿 테스트 진입을 수정한 뒤 저장·재열기, 주간 계획, 지연 수신 3건 통과. | `workout-notes-ipad.log`, `workout-notes-ipad-wide.log` |
| Duo 접힘 | 외부 LCD 1398×2034. 저장·건너뛰기와 계획 3건 통과. 소프트웨어 키보드 위로 회고 버튼을 스크롤하도록 테스트를 수정한 뒤 지연 수신 1건 통과. | `workout-notes-duo-outer.log`, `workout-notes-duo-outer-retry.log`와 활성 디스플레이 확인 |
| Duo 펼침 | 내부 LCD-1 2007×2853. 회고 저장·건너뛰기, 주간 계획 및 지연 수신 4/4 통과. | `workout-notes-duo-inner.log`와 활성 디스플레이 확인 |
| 운동 달력 통합 W15 | iPhone 3/3, iPad 1/1, Duo 접힘 1/1, 펼침 1/1. 종목 메모·직전 세트 재진입, 루틴의 준비 화면 진입, 달력의 일정·실제 운동·휴식일 표시를 확인했다. | `workout-notes-iphone-calendar.log`, `workout-notes-ipad-calendar.log`, `workout-notes-duo-outer-calendar.log`, `workout-notes-duo-inner-calendar.log` |
| Apple Watch Series 12 46mm | 가상 스쿼트에서 세트를 시작하고 메모를 열어 마지막 문장까지 스크롤. UI 1/1 통과. | `workout-notes-watch-ui-recent.log`, 미리보기와 스크롤 후 PNG |
| 실제 iPhone→Watch 전송 | 기본 라이브러리가 40,000바이트 inline 기준을 초과해 파일 전송을 사용한다. Simulator에서는 해당 API의 기기 간 전달을 확인할 수 없다. | [Apple의 파일 전송 문서](https://developer.apple.com/documentation/watchconnectivity/wcsession/transferfile%28_%3Ametadata%3A%29) |
| CloudKit | 앱의 주 SwiftData 저장소는 iPhone·Watch 모두 로컬 구성이며, 기존 V20 저장소의 V21 열기와 백업 복원을 확인했다. 운영 iCloud 수신은 미검증이다. | [마이그레이션 테스트](../../DUNETests/AppMigrationPlanTests.swift), [백업 복원 테스트](../../DUNETests/AppOwnedBackupTests.swift) |

[실제 화면 및 접근성 기록](../design/phone-design-map/actual/workout-notes-2026-12-05/index.html) · [설계 맵](../design/layout-map/workout-notes.md) · [구현 계획](../plans/2026-12-05-workout-notes.md) · [데이터 설계](../solutions/architecture/2026-12-05-workout-notes.md)

## 변경 확인 가이드

| 화면 | 경로와 기대 결과 |
|---|---|
| 다음 운동 준비 | Activity → 주간 계획 → 종목에서 기구 설정을 입력하고 다시 연다. 같은 종목의 메모와 직전 세트가 보인다. 다른 종목에 같은 메모가 나타나지 않는다. |
| 세트 중 Watch | 해당 종목의 세트를 시작하고 메모 행을 누른다. 긴 메모는 마지막 줄까지 스크롤할 수 있다. |
| 완료·운동 기록 | 마지막 세트 → 운동 종료 → 종목 메모와 오늘 회고를 각각 입력하고 저장한다. 방금 저장한 기록에는 두 내용이 구분되고, 다음번 운동 준비에는 종목 메모가 보인다. |
| 회고 건너뛰기 | 완료 화면에서 종목 메모만 입력하고 회고를 건너뛴다. 운동 기록과 종목 메모가 남고 회고는 비어 있어야 한다. |
| Watch 기록 대기 | 연결할 기록이 도착하기 전에 회고를 쓰고 앱을 다시 연다. 제출한 회고는 같은 운동 ID의 기록이 도착하면 연결되고, 이미 다른 회고가 있으면 두 값을 보존한다. |
