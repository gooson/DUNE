---
topic: Unit CI failure hardening
tags: [github-actions, unit-tests, xcscheme, test-host, compiler-diagnostics]
date: 2026-12-23
category: plan
status: implemented
confidence: high
related_solutions:
  - docs/solutions/general/2026-11-30-watch-scheme-format-and-location-delegate.md
  - docs/solutions/testing/2026-03-08-actions-unit-test-timeout-and-locale-drift.md
---

# Unit CI 반복 실패 개선

## 배경

최근 48시간의 Actions 실행에서 Watch scheme 준비 실패 15건, iOS test runner 연결 실패 4건, 과거 컴파일 실패 2건을 확인했다.

커밋 `c242dfdda`에서 세 Watch scheme에 `buildArchitectures = "Automatic"`이 추가됐지만 기존 정규화 함수는 해당 기본 속성을 제거했다. main의 기존 정규화 테스트에서 같은 불일치를 재현했다.

iOS 연결 실패는 빌드와 simulator readiness 완료 후 발생했다. 기존 테스트 호스트는 빈 root view를 표시하기 전에 앱 runtime, 알림, App Intents, 위젯과 Nearby 서비스를 초기화했다. 정확히 어떤 시스템 호출이 대기 상태를 일으켰는지는 확인되지 않았다.

두 경기 컴파일 실패는 `CompetitionComponents.swift:83–84`의 이전 `WorkoutBadgeMedalArtwork` initializer에서 발생했다. `d7ae5c44a`, `7be63b690`에서 수정됐으며 최신 iOS #1120은 성공했다.

## 요구사항 및 접근

- 누락되거나 명시된 Watch Automatic architecture를 저장소의 XML 형식에 맞추고 명시적인 다른 속성값을 유지한다. 재생성 결과와 HEAD의 원본 비교 검사를 유지한다.
- Watch CI의 비용이 큰 준비 단계보다 먼저 정규화 회귀 테스트를 실행한다. 해당 테스트와 clean filter의 경로를 workflow에 등록한다.
- hosted unit test는 production App을 초기화하기 전에 최소 SwiftUI 앱으로 분기한다. presentation test용 실제 UIWindowScene을 제공하고 일반 실행과 UI test는 기존 DUNEApp으로 들어간다.
- build-for-testing의 컴파일 오류를 console에 출력하고 원래 종료 코드와 전체 artifact를 보존한다. 이미 수정된 경기 코드는 유지한다.

## 영향받는 파일

| 파일 | 변경 |
|---|---|
| `scripts/lib/regen-project.sh` | Watch architecture 정규화와 기존 프로젝트 사용 |
| `scripts/tests/test-watch-scheme-normalization.py` | 기본, 누락, 명시적 architecture 회귀 테스트 |
| `.github/workflows/test-unit.yml` | Watch 조기 검증과 경로 필터 |
| `DUNE/App/DUNEApp.swift` | 앱 초기화 전 unit host 분기 |
| `DUNETests/LaunchExperiencePlannerTests.swift` | 실행 환경 분기와 실제 unit host 회귀 테스트 |
| `scripts/test-unit.sh`, `scripts/tests/test_unit_test_runner.py` | 초기 컴파일 진단과 실패 경로 회귀 테스트 |

## 구현 및 검증 순서

1. Watch 정규화 실패를 재현하고 예전 XML에서 생략되던 기본값과 명시적 다른 값도 검증한다. 정규화 fixture, shell 구문 검사 및 HEAD 비교용 실행기 fixture를 실행한다.
2. 기존 앱 파일에 unit host 진입점을 구현한다. 표준 전용 simulator 실행기로 `LaunchExperiencePlannerTests`, `CompetitionMedalAssetTests`, `AppIntentStoreTests`, `CardioAtlasLiveRestorePresentationTests/testOpenStairDetailShowsRestoredLocalPin`을 실행한다. 수정된 경기 코드의 컴파일도 함께 확인한다. 기존 일반 출시 및 Today navigation UI selector로 production 실행 경로를 추가 확인한다. 앱 레이아웃과 디자인맵 변경은 필요하지 않다.
3. 마지막 80줄보다 앞에 있는 컴파일 오류도 출력하도록 한다. 실패 종료 코드 65에서 simulator 부팅과 테스트가 시작되지 않는지 확인한다.
4. 실행기 계약 테스트, 변경 리뷰, solution 문서화를 수행한다. hosted CI의 실제 결과는 새 GitHub 실행에서 확인한다.

## 경계 조건 및 위험

| 조건 | 처리 |
|---|---|
| Watch scheme에 Automatic이 이미 존재 | 반복 정규화해도 동일 |
| Universal 등 명시적 architecture | 명시적 설정 유지 |
| XCTest UI 실행 인자 존재 | production App 선택 |
| 테스트에서 기존 UIWindowScene으로 UIWindow 생성 | 최소 host가 실제 scene 제공 |
| 컴파일 오류 뒤에 긴 컴파일 출력 존재 | 제한된 진단 요약 및 전체 artifact 보존 |
| GitHub simulator 인프라 정체 | readiness, deadline 보호 유지 및 원격 결과 별도 확인 |

로컬 환경에 XcodeGen이 없으므로 기존 프로젝트를 대상으로 `--no-regen`으로 검증한다. CI는 기존 XcodeGen 설치와 재생성 경로를 유지한다.

Xcode 27.3 전용 iPhone에서 build-for-testing이 성공했고 Swift Testing 22개(3 suites)와 presentation XCTest 1개가 통과했다. 기존 App Intents, 위젯 publisher, Nearby 시작 메시지는 로그에서 확인되지 않았다. 추가 일반 출시 UI 검증의 첫 시도는 repository simulator lock이 180초간 유지되어 실행 전에 종료됐다.
저장소 잠금 해제를 확인한 뒤 같은 전용 iPhone에서 일반 출시 및 Today 내비게이션 UI 테스트 2개를 재개했고 모두 통과했다. 최초 lock 실패는 실행 기록에 보존했다.
