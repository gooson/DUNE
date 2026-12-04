---
tags: [simctl, simulator-boot, bootstatus, false-success, ios, watchos]
category: testing
date: 2026-12-04
status: implemented
severity: important
related_files:
  - scripts/lib/simulator-boot.sh
  - scripts/tests/test-simulator-boot.py
  - scripts/codex-pipeline.py
related_solutions:
  - 2026-04-06-ci-simulator-boot-hardening.md
  - 2026-12-03-current-simulator-lock-audit-profile.md
---

# 시뮬레이터 부팅에 필요한 확인 조건

## 문제

`simctl boot`가 “could not reach Booted state” 오류를 반환했을 때 iOS·Watch 테스트의 공유 helper가 즉시 성공을 반환했다. 오류 내용에 `Booted`가 포함됐기 때문이다. 대체 조회에서도 이름에 같은 단어가 있는 기기나 대상과 ID 일부를 공유하는 기기의 행이 성공 근거가 될 수 있었다.

## 해결

부팅 요청의 출력은 진단에 사용한다. `simctl bootstatus <UDID> -b`가 성공하면 부팅을 확인한다. 이 호출이 먼저 실패하면 동일한 시도 제한 안에서 `simctl list devices -j`가 성공하고 해당 UDID의 상태가 `Booted`인지 검사한다. 실패한 조회와 잘못된 JSON은 다음 시도 또는 시간 제한으로 이어진다. 대상 기기 선택과 외부 deadline은 기존 실행기가 담당한다.

## 재현과 예방

`python3 -B scripts/tests/test-simulator-boot.py -v`로 오류 문구, 정상 확인, 다른 기기와 Shutdown 상태, 잘못된 JSON, 조회 실패, 시간 제한을 재현할 수 있다. iOS·Watch unit과 UI 실행기는 같은 helper를 사용한다. 공유 파일을 수정할 때는 잠금 획득 이전 동작을 검토하고 기존 감사 프로필과 새 프로필을 함께 유지한다.

## 교훈

명령 오류에 들어 있는 상태 이름은 진단 정보다. 종료 상태 또는 구조화된 기기 상태와 대상 식별자가 일치할 때 성공을 기록한다.
