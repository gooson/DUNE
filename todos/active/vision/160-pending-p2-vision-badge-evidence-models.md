---
source: review/architecture
priority: p2
status: pending
created: 2026-12-27
updated: 2026-12-27
---

# DUNEVision 배지 집계의 모델 의존성 확인

기준 커밋 `a0550eceb`의 `DUNE/Data/Services/BadgeUniverseHealthEvidence.swift` 36·40행은 `InBodyMeasurementRecord`, `PostureAssessmentRecord`를 조회한다. `DUNE/project.yml`의 DUNEVision 대상은 해당 서비스 파일을 포함하지만 두 모델은 포함하지 않는다. 실내외 전환에서 수정하지 않은 기존 의존성이다.

- 재현 명령은 `scripts/build-target.sh --platform visionos --scheme DUNEVision --build`이다.
- visionOS에서 이 집계가 필요한지 확인한 뒤 대상 소스와 저장소 스키마를 일치시킨다. 필요 없는 경우 해당 서비스의 대상 포함 범위를 검토한다.
- 완료 시 위 빌드와 배지 집계 소비자를 검사한다. 실내외 구간 모델의 별도 타입 검사로 전체 앱 빌드를 대체하지 않는다.
