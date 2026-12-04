---
tags: [ci, xcode, watchos, simulator, destination]
category: testing
date: 2026-12-05
severity: important
status: implemented
related_files: [scripts/lib/verify-simulator-ready.py, scripts/tests/test_simulator_readiness.py, scripts/tests/test_unit_test_runner.py]
related_solutions: [2026-11-15-ci-model-evaluations-and-watch-readiness.md]
---

# Xcode 출력에서 시뮬레이터 대상 필드 확인하기

## Problem

Watch 단위 테스트에서 컴파일이 끝나면 CoreSimulator와 Xcode의 대상 목록을 대조한다. 기존 파서는 Xcode의 출력 행 전체에서 문자열을 검색했다. ID나 아키텍처가 빠져도 표시 이름에 같은 텍스트가 있으면 준비 완료로 판정했다. 현재 Xcode의 `Destinations incompatible with … scheme:` 구간 경계도 인식하지 못했다.

## Solution

이전 `Available destinations` 형식과 현재 Xcode의 호환 대상 섹션을 인식한다. 행 안의 구조화된 플랫폼, 장치 ID, OS 및 아키텍처를 대조한다. 이름을 읽기 시작하면 이후 텍스트를 이름으로 유지한다. 명시적인 오류 필드는 거부한다. 이름에 `, error:` 구분자가 들어 있으면 전체 이름이 CoreSimulator의 이름과 일치할 때만 준비 완료를 허용한다.

기준 구현에서 일곱 가지 오판을 재현했다. 후속 리뷰에서 확인한 오류와 표시 이름 사례를 포함해 준비 판정 계약과 표준 Watch 실행기의 모의 호출을 검증했다. 이 Mac의 읽기 전용 Xcode 대상 목록도 CLI에 재생했다.

## Prevention

장치 이름은 자유 텍스트로 다룬다. 현재 Xcode가 실제 반환한 섹션 헤더, 플레이스홀더와 제외 행, 필드처럼 보이는 장치 이름을 함께 고정 입력으로 검증한다. 새 포맷을 지원할 때에는 시뮬레이터 부팅과 테스트 실행을 분리하고, 대상 목록의 실제 형식부터 확인한다.

## Lessons Learned

이 Mac과 이전 테스트 입력의 Xcode 섹션 이름이 서로 달랐다. 테스트 실행기의 모의 출력과 실제 목록 재생을 함께 사용해야 대상 판정을 강화하면서 기존 형식도 확인할 수 있다.
