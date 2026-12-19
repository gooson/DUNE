# TestFlight Siri diagnostics review

## Review scope

The feature adds a conditional Settings route, a bounded local request / observation store, scoped local notifications, explicit Watch reply handling, capability and three-language strings. Normal workouts are outside this path.

Review perspectives: security, performance, architecture, data-integrity, simplicity, swift-ui-expert, apple-ux-expert, app-quality-gate, ui-test-expert.

Skipped: agent-native (No agent/prompt/config changes); perf-optimizer (No bulk processing; bounded history and dedicated performance review).

## Findings

| ID | Priority | Finding | Resolution |
|---|---|---|---|
| ARCH-01 | P2 | 응답 전 종료 시 예약 ID 유실 가능 | 전송 전 unknown record와 pending ID 저장 |
| DATA-01 | P2 | delivered snapshot 이후 pending이 배달될 수 있음 | pending 취소 후 pending·delivered ID 합집합 제거 및 단위 테스트 |
| DATA-02 | P2 | 최신 결과 버튼이 다른 대상 기기를 정리할 수 있음 | 현재 결과 target 사용 및 기기를 표시하는 버튼 |
| DATA-03 | P2 | 이전 결과 재조회 불가 | 20건 제한 목록과 개별 결과 관찰/복사 |
| DATA-04 | P2 | 응답 후 새 레코드로 덮어씀 | 동일 ID 레코드 유지 및 예약/에러만 갱신 |
| ARCH-02 | P2 | 기존 테스트는 모델 수준에 집중 | 서비스 gate/센터 주입, 8개 분기 테스트 |
| UX-01 | P2 | 상태 및 영수증 값이 압축될 수 있음 | 접근성 크기에서는 세로 배치 |
| UX-02 | P2 | 승인안의 메뉴 배지가 없었음 | 설정 진입에 TestFlight 배지 추가 |
| UI-01 | P2 | 10초 예약과 스크롤 시간이 경쟁 | 20초 예약 및 빠른 취소 확인 |
| UI-02 | P2 | 옵션/5개 결과 존재만 확인 | 옵션 변경과 5개 관찰 선택, 저장 수 검사 |
| L10N-01 | P2 | 계획서에 6개 언어를 잘못 기록 | 실제 앱 문자열 카탈로그 3개 언어로 교정 |
| PERF-01 | P3 | 동일 대상의 요청 겹침 | 대상별 진행 중 조회 합침 |
| SIMPLE-01 | P3 | 저장 결과 상태를 자유 문자열로 사용 | 기존 raw value를 유지하는 Codable enum |
| UX-03 | P3 | Watch 연결 및 잠금 안내 차이 | 대상별 안내 및 전경 조건 분기 |

All 14 findings resolved (P1 0, P2 11, P3 3). The five iPhone UI methods passed cumulatively after test-only repair of scrolling and the switch tap target. The iPad test and both Duo postures passed; its short viewport required scrolling to materialize the scheduled receipt.

## Evidence

- Generic device build succeeded, including the Watch target.
- 14 targeted Swift Testing tests in both diagnostics suites passed.
- Five distinct iPhone UI methods, one iPad method and the Duo folded and unfolded executions passed (eight method/device results). The Korean capture exports 16 original screenshots with recorded attachment names, device and application commit.
- Duo folded LCD (1398 × 2034 portrait) and unfolded LCD-1 (2853 × 2007 landscape) were verified with direct host captures and active-panel readback before and after both runs.
- The initial iPad and Duo lock timeouts occurred before tests. A short Duo viewport deferred materializing the receipt; its test scrolls before checking it now. The app code did not change during UI repair.
- The full source-inventory generator reports presentation targets that already existed in the base; S12 resolves to the actual new SwiftUI declaration at line 266. The inventory and actual gallery entry are updated for this feature.
- See the [actual design map](../design/phone-design-map/actual/testflight-siri-diagnostics-2026-12-19/index.html) for the capture and outstanding platform scope.
- A signed TestFlight installation on paired physical devices and Siri reading / lock-screen / headphone observation remain the testing purpose.
