---
topic: workout-notes
date: 2026-12-05
status: approved
confidence: medium
related_solutions: [2026-03-08-watch-template-sync-background-request]
---
# 종목 메모와 운동 회고

Activity에서 같은 종목을 다음에 열면 기구 설정을 다시 볼 수 있다. 운동 뒤 쓴 회고는 그 운동에만 연결한다. 승인된 reflection 경로의 예시는 레그프레스, 좌석 4번, 종료한 하체 운동이다.

| 단계 | 영향 파일 및 동작 | 검증 |
|---|---|---|
| 저장 | ExerciseRecord의 기존 memo와 과거 기록을 보존하고 종목 ID로 조회하는 재사용 메모를 추가한다. AppSchemaVersions와 AppOwnedBackup의 호환성을 확인한다. | 이전 버전 가상 저장소 열기, 기존 메모 보존, 백업 복원, 삭제·동시 편집 |
| iPhone | ExerciseDetailSheet, 운동 완료 및 기록 상세에 종목 메모와 회고를 연결한다. Watch 기록이 늦게 도착하면 입력한 값을 동일 운동에 연결한다. | 입력·저장·재진입, 빈 회고 건너뛰기, 다른 운동·종목 격리 |
| Watch | 기존 WatchExerciseLibraryPayloadBuilder와 연결 관리자의 캐시·재연결 경로를 사용한다. 운동 중 현재 종목에 맞는 메모를 보여준다. | 구형 payload, 연결 해제·재전송·삭제, 운동 화면에서 가상 메모 확인 |
| 실제 화면 | 전용 시뮬레이터에서 운동 전, 운동 중, 완료·건너뛰기, 저장된 결과와 연결 대기를 캡처한다. | 기기별 targeted XCTest와 새 PNG·접근성. 기존 테마와 실제 디자인맵 연결 |
| 출시 | 변경분을 리뷰하고 수정한 뒤 해결책을 기록한다. UI와 데이터 검증이 모두 통과하면 PR을 연결하고 머지한다. | 실제 HEAD, 테스트 결과, 리뷰와 PR 상태 |

운동 이름이나 발생 시각만으로 회고를 연결하면 같은 운동을 두 번 기록할 때 덮어쓸 수 있다. 운동 ID와 종목 ID를 구분하고, 재시도·공백 입력·구형 기기와 비어 있는 저장소를 검사한다. 가상 기록만 사용한다.
