---
name: review-ship
description: DUNE 브랜치의 코드 리뷰부터 발견된 문제 수정, 검증, PR 출시까지 이어서 진행해 달라는 요청에 사용합니다.
metadata:
  short-description: DUNE 코드 리뷰와 PR 출시
---

# Review and ship

1. 대상 브랜치와 PR을 확인하고 저장소의 [.claude/skills/review/SKILL.md](../../../.claude/skills/review/SKILL.md)에 따라 변경사항을 리뷰한다. 위임과 검증 범위는 [.codex/skill-compat.md](../../skill-compat.md)를 따른다.
2. 요청 범위의 문제를 수정하고 변경한 동작을 검증한다. 먼저 [검증 재사용 기준](../../token-efficiency.md)을 대조해 현재 소스·환경·selector에 유효한 기존 성공 증거를 그대로 사용한다. 이미 통과한 build/unit/UI/도구 검증은 다시 실행하지 않고 기존 증빙을 기록하며, 수정·base 통합으로 영향받거나 누락·실패한 검사만 수행한다. 시뮬레이터가 필요하면 [전용 시뮬레이터 사용](../../skill-compat.md#전용-시뮬레이터-사용)을 적용한다. 현재 diff를 기준으로 P1·P2 지적 사항이 해소됐는지 확인한다. 이 단계에서 첫 푸시가 필요하면 Ship에 들어가기 전에도 [원격 출시 승인 전달](../../skill-compat.md#원격-출시-승인-전달)을 적용한다.
3. 사용자가 정한 검증·머지 조건이 충족되면 [.claude/skills/ship/SKILL.md](../../../.claude/skills/ship/SKILL.md)와 [CI 대기 없는 Ship](../../skill-compat.md#ci-대기-없는-ship)에 따라 기존 PR을 이어가거나 새 PR을 만든다. PR 생성·갱신과 머지에도 같은 승인 범위를 전달한다. 작업 채팅에 PR을 연결하고 사용자가 요청한 단계까지 진행한 뒤 실제 결과를 보고한다.
4. linked worktree에서 머지까지 진행했다면 [Ship의 로컬 정리](../../skill-compat.md#ship의-로컬-정리)를 적용한다. 같은 채팅에서 시뮬레이터·DerivedData 잔여와 worktree 제거 결과를 확인해 보고한다.
