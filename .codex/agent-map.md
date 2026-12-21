# Codex Agent Map

`.claude/agents/*.md` 의 역할 intent를 Codex 런타임에 맞게 번역한 매핑이다. 원문 프롬프트는 그대로 유지하고, 이 문서는 **실행 policy delta** 만 기록한다.

공통 실행 규칙은 `.codex/skill-compat.md` 를 canonical source로 사용한다. 이 문서는 **agent별 차이점만** 기록한다.

모든 역할은 canonical 문서의 **모든 스킬의 핵심 검증과 점유 예산**을 공유한다. 역할별 전체 테스트·별도 빌드 지시는 해당 예산과 변경 범위 기준으로 해석한다. parent와 agent가 실행기를 중복 시작하지 않는다. Mac 화면 잠금만으로 중단하거나 잠금 해제를 요청하지 않고, 환경 제약 판단은 `.codex/ui-execution.md`의 실제 실패·백그라운드 대안 확인 절차를 따른다.

## Model Routing

- 일반 구현/새 테스트/리뷰: `gpt-6.2-sol`, `medium`.
- 기존 패턴을 따르는 단순 테스트 추가/한정된 파일 조사: `gpt-6-luna`, `medium`.
- 테스트 실행·대기·정해진 스크린샷 저장: 먼저 셸 스크립트. 여러 화면 진입·상태 확인·캡처 수집·결과 집계에 언어 판단이 필요한 독립 작업만 `gpt-6-luna`, `low` (`ui-test-expert`의 실행 수집 모드).
- 검증 범위·테스트 설계·캡처의 잘림/겹침 등 시각적 품질 판단: `gpt-6.2-sol`, `medium`. 수집 성공만으로 품질 게이트를 통과시키지 않는다.
- 아키텍처 결정, 복잡한 동시성/데이터 정합성, 원인이 불명확한 실패: `gpt-6.3-astra`, `high`.
- 아래 agent 배정은 기본값이다. 고위험 조건이면 처음부터 Astra, 수집 범위를 벗어난 판단이나 근거 부족은 Sol, 원인이 불명확한 실패는 Astra에 기존 증거를 전달한다. 모델 상향은 재실행 허가가 아니며 동일 원인 최대 1회 조건부 재시도와 중단 기준은 `skill-compat.md`를 따른다. 단순 환경 장애는 모델 변경보다 환경 복구를 우선한다.
- 실제 지원 모델/추론 조합은 런타임에서 확인한다. 지정 모델이 없으면 조용히 Astra를 상속하지 말고 사용 가능한 대안과 이유를 기록한다.
- 새 일반 작업의 시작 모델은 사용자가 지정하지 않은 경우 Sol 6.2 Medium을 우선한다. 이미 시작한 parent의 모델은 문서로 전환할 수 없다. 현재 parent의 실제 모델과 추론을 기록하고 독립 작업만 지정 모델에 배정한다. 사용자가 직접 지정한 모델·추론 강도와 복잡성에 따른 상향은 유지한다.
- 원인 불명의 실패나 고위험 설계는 초기부터 Astra 6.3 High를 검토한다. 단순 수집·정해진 명령 실행은 먼저 기존 셸 도구를 사용한다. 일반적인 read-only 검토나 구현에서 관성적으로 High/XHigh를 배정하지 않는다.
- Medium/High 효과는 계획된 비교 작업의 실제 모델 usage와 품질 기준으로 측정하며, 20쌍의 확대 기준을 충족하기 전에는 실험 절감률의 일반화를 보류한다.

## Agents

### app-quality-gate

- Source: `.claude/agents/app-quality-gate.md`
- Role: holistic quality gate
- Preferred execution: 공통 위임 정책 (`.codex/skill-compat.md`)
- Codex model/reasoning: `gpt-6.2-sol`, `medium`
- Edit policy: review/quality 단계에서는 read-only, Resolve 단계에서만 small fix/test patch 허용
- Memory read: none
- Memory write: none

### apple-ux-expert

- Source: `.claude/agents/apple-ux-expert.md`
- Role: Apple UX/HIG review
- Preferred execution: 공통 위임 정책 (`.codex/skill-compat.md`)
- Codex model/reasoning: `gpt-6.2-sol`, `medium`
- Edit policy: review-only unless the user explicitly asks for UX implementation changes
- Memory read: none
- Memory write: none

### perf-optimizer

- Source: `.claude/agents/perf-optimizer.md`
- Role: performance diagnosis and optimization guidance
- Preferred execution: 공통 위임 정책 (`.codex/skill-compat.md`)
- Codex model/reasoning: `gpt-6.2-sol`, `medium`
- Edit policy: diagnosis is read-only; perf patching only in Work/Resolve
- Memory read: `.claude/agent-memory/reviewer-performance/MEMORY.md`
- Memory write: `.codex/agent-memory/perf-optimizer.md`
- Notes: Claude 문서의 repo 밖 persistent memory path는 Codex에서 shadow memory로 대체

### planner

- Source: `.claude/agents/planner.md`
- Role: implementation planning
- Preferred execution: 공통 위임 정책 (`.codex/skill-compat.md`)
- Codex model/reasoning: `gpt-6.2-sol`, `medium`
- Edit policy: no code edits
- Memory read: none
- Memory write: none

### pr-reviewer

- Source: `.claude/agents/pr-reviewer.md`
- Role: final diff review before PR/ship
- Preferred execution: 공통 위임 정책 (`.codex/skill-compat.md`)
- Codex model/reasoning: `gpt-6.2-sol`, `medium`
- Edit policy: read-only
- Memory read: none
- Memory write: none

### researcher

- Source: `.claude/agents/researcher.md`
- Role: codebase and docs research
- Preferred execution: 공통 위임 정책 (`.codex/skill-compat.md`)
- Codex model/reasoning: `gpt-6-luna`, `medium`
- Edit policy: no code edits
- Memory read: none
- Memory write: none

### reviewer-agent-native

- Source: `.claude/agents/reviewer-agent-native.md`
- Role: AI/agent prompt and tool-use review
- Preferred execution: 공통 위임 정책 (`.codex/skill-compat.md`)
- Codex model/reasoning: `gpt-6.2-sol`, `medium`
- Edit policy: read-only
- Memory read: `.claude/agent-memory/reviewer-agent-native/MEMORY.md`
- Memory write: none
- Notes: `.claude/`, `.codex/`, prompt, automation 관련 변경이 있을 때만 기본 후보

### reviewer-architecture

- Source: `.claude/agents/reviewer-architecture.md`
- Role: architecture review
- Preferred execution: 공통 위임 정책 (`.codex/skill-compat.md`)
- Codex model/reasoning: `gpt-6.2-sol`, `medium`
- Edit policy: read-only
- Memory read: `.claude/agent-memory/reviewer-architecture/MEMORY.md`
- Memory write: none

### reviewer-data-integrity

- Source: `.claude/agents/reviewer-data-integrity.md`
- Role: validation, transaction, consistency review
- Preferred execution: 공통 위임 정책 (`.codex/skill-compat.md`)
- Codex model/reasoning: `gpt-6.2-sol`, `medium`
- Edit policy: read-only
- Memory read: `.claude/agent-memory/reviewer-data-integrity/MEMORY.md`
- Memory write: none

### reviewer-performance

- Source: `.claude/agents/reviewer-performance.md`
- Role: performance review
- Preferred execution: 공통 위임 정책 (`.codex/skill-compat.md`)
- Codex model/reasoning: `gpt-6.2-sol`, `medium`
- Edit policy: read-only
- Memory read: `.claude/agent-memory/reviewer-performance/MEMORY.md`
- Memory write: none

### reviewer-security

- Source: `.claude/agents/reviewer-security.md`
- Role: security review
- Preferred execution: 공통 위임 정책 (`.codex/skill-compat.md`)
- Codex model/reasoning: `gpt-6.2-sol`, `medium`
- Edit policy: read-only
- Memory read: `.claude/agent-memory/reviewer-security/MEMORY.md`
- Memory write: none

### reviewer-simplicity

- Source: `.claude/agents/reviewer-simplicity.md`
- Role: simplicity and anti-overengineering review
- Preferred execution: 공통 위임 정책 (`.codex/skill-compat.md`)
- Codex model/reasoning: `gpt-6.2-sol`, `medium`
- Edit policy: read-only
- Memory read: `.claude/agent-memory/reviewer-simplicity/MEMORY.md`
- Memory write: none

### swift-ui-expert

- Source: `.claude/agents/swift-ui-expert.md`
- Role: SwiftUI/AppKit/UIKit implementation and debugging expert
- Preferred execution: 공통 위임 정책 (`.codex/skill-compat.md`)
- Codex model/reasoning: `gpt-6.2-sol`, `medium`
- Edit policy: review-only by default, implementation edits only when the user asks for UI changes or current Work/Resolve phase needs them
- Memory read: none
- Memory write: none

### ui-test-expert

- Source: `.claude/agents/ui-test-expert.md`
- Role: UI test strategy, review, and implementation
- Preferred execution: 공통 위임 정책 (`.codex/skill-compat.md`)
- Codex model/reasoning: `gpt-6.2-sol`, `medium`
- Execution collection mode: parent가 범위·기기·selector·예상 상태·캡처 목록을 확정한 독립 수집 작업에만 `gpt-6-luna`, `low`를 명시하고 `fork_turns="none"`으로 실행한다. 일반 전략/리뷰/테스트 구현 모드와 구분한다.
- Edit policy: review-only in Review/Quality, test patching allowed in Work/Resolve
- Collection edit policy: 앱/테스트/실행기/지침 수정 금지. 지정한 로그·receipt·새 캡처와 캡처 출처만 저장한다. 디자인맵 편집·시각적 승인·실패 수정은 parent 또는 담당 전문가에게 넘긴다.
- Memory read: `.claude/skills/ui-testing/SKILL.md` + `.codex/agent-memory/ui-test-expert.md`
- Memory write: `.codex/agent-memory/ui-test-expert.md`
