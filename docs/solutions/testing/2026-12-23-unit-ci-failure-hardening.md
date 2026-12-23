---
tags: [github-actions, ci, unit-tests, xcodegen, xcscheme, xc-test-host, app-intents, compiler-diagnostics]
category: testing
date: 2026-12-23
status: implemented
severity: important
related_files:
  - scripts/lib/regen-project.sh
  - scripts/tests/test-watch-scheme-normalization.py
  - .github/workflows/test-unit.yml
  - DUNE/App/DUNEApp.swift
  - DUNETests/LaunchExperiencePlannerTests.swift
  - scripts/test-unit.sh
  - scripts/tests/test_unit_test_runner.py
related_solutions:
  - docs/solutions/general/2026-11-30-watch-scheme-format-and-location-delegate.md
  - docs/solutions/testing/2026-03-08-actions-unit-test-timeout-and-locale-drift.md
---

# Unit CI Watch scheme, hosted test 시작, 컴파일 진단

## Problem

12월 23일까지 최근 48시간 동안 플랫폼별 작업 실패 25건을 조사했다. Watch scheme 준비 실패 15건, iOS runner 연결 중단 4건, 컴파일 실패 2건을 포함한다.

- **Watch** — 커밋 `c242dfdda`에서 세 Watch scheme에 `buildArchitectures = "Automatic"`이 추가됐지만 공통 정규화 함수는 해당 기본값을 제거했다. 수정 전 정규화 fixture에서 `Regenerated Watch scheme differs from HEAD`의 원인이 되는 불일치를 재현했다.
- **iOS** — 빌드와 simulator readiness 완료 후 Xcode가 `The test runner hung before establishing connection.`을 반환했다. 기존 unit host는 `Color.clear`를 표시하기 전에 production App을 초기화하고 서비스 modifier를 구성했다. 로그에는 App Shortcut 갱신 오류, 위젯 App Group 접근 오류, Nearby 계정 또는 자격 증명 메시지가 있었다. 테스트 시작 전 외부 작업이 실행된 사실은 확인됐지만 정확히 멈춘 시스템 호출은 미확인이다.
- **컴파일** — #1070, #1071은 `CompetitionComponents.swift:83–84`에서 `WorkoutBadgeMedalArtwork` initializer의 `symbol:isPersonalRecord:diameter:`가 `artwork:isUnlocked:diameter:`로 변경되고 String 대신 `WorkoutMedalArtwork`를 요구하면서 실패했다. 두 실행의 전체 build artifact에서 컴파일 오류를 확인했다. `d7ae5c44a`에서 호출을 수정했고 `7be63b690`에서 이미지 리소스 기반으로 전환했다. 조사 당시 최신 iOS #1120은 통과했다.

## Solution

| 변경 | 동작 |
|---|---|
| Watch scheme 정규화 | Automatic 값을 유지하고 예전 XML에서 누락된 경우 추가한다. 명시적 다른 architecture 값, 기존 version 및 test plan 처리는 유지한다. |
| Watch CI 준비 단계 | 의존성 설치 전 정규화 계약을 검사한다. 재생성된 Watch scheme과 Git HEAD의 원본 비교를 유지한다. |
| iOS 앱 진입 | XCTest configuration이 존재하고 기존 UI test 인자가 없으면 DUNEApp 생성 전에 최소 SwiftUI unit host를 선택한다. 실제 UIWindowScene을 제공하면서 production 저장소, 알림, App Intents, 위젯, Nearby 동기화 초기화를 피한다. |
| 빌드 실패 출력 | 로그 마지막 부분과 함께 전체 build log의 진단을 요약한다. 원래 종료 코드 및 전체 artifact를 보존한다. |
| 기존 프로젝트 테스트 | 실제 재생성이 필요할 때 XcodeGen을 요구한다. 기존 프로젝트의 `--no-regen` 실행은 XcodeGen 설치 없이 컴파일할 수 있다. |

## Verification

- 세 Watch scheme의 저장소 형식, 누락된 architecture 기본값, 명시적 override, clean filter와 idempotence를 검사했다. iOS scheme의 기존 형식 유지도 검사했다.
- Unit runner fixture는 컴파일 오류 뒤에 80줄 이상의 출력이 있더라도 진단이 표시되고 실패한 빌드 이후 simulator boot 및 테스트가 실행되지 않음을 검증했다. Python 계약 테스트 48개 통과.
- Xcode 27.3 전용 iPhone에서 build-for-testing 성공 후 Swift Testing 22개(3 suites)와 `CardioAtlasLiveRestorePresentationTests.testOpenStairDetailShowsRestoredLocalPin` 1개가 통과했다. 실제 UIWindowScene, 일반 및 UI test 실행 분기, 초기화하지 않은 production App Intent store를 확인했다. 경기 메달 asset 테스트도 통과했다. 기존 세 외부 서비스의 시작 메시지는 로그에서 확인되지 않았다.
- 추가 출시 UI 검증의 최초 실행은 다른 실행의 repository simulator lock이 180초간 유지되어 시작 전에 종료됐다. 잠금 해제 후 같은 전용 iPhone에서 일반 출시와 Today 내비게이션 UI 테스트 2개가 실패·건너뜀 없이 통과했다. 변경 후 원격 CI 결과는 runner 이미지와 시스템 상태를 함께 확인해야 한다.

## Prevention

- 공통 scheme 정규화와 Git clean filter를 저장소 XML 형식에 맞춘다. 생략된 기본값 및 명시적 override를 모두 검사한다.
- unit host는 production App 초기화보다 앞에서 분기한다. 단위 테스트에서는 명시적인 model container와 service instance를 사용하고 UI test는 production App을 실행한다.
- build artifact와 최종 테스트 결과를 함께 확인한다. 컴파일 실패, runner 연결 중단, 실제 테스트 실패의 원인에 맞춰 조치한다.

## Lessons Learned

Scheme의 XML 기본값 변경만으로 실제 동작이 같더라도 CI 원본 비교에 실패할 수 있다. 정규화와 저장소의 기본값을 일치시키면 해당 실패를 예방할 수 있다. 실제 UIKit presentation test의 window scene은 production runtime 초기화 없이 제공할 수 있다. CI의 정확한 실행 안정성은 원격 runner 결과에서 별도로 검증한다.
