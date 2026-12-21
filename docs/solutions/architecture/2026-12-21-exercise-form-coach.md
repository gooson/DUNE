---
tags: [posture, biomechanics, vision, avfoundation, video-analysis, timestamp, repetition, watch-connectivity, local-storage]
category: architecture
date: 2026-12-21
severity: important
related_files:
  - DUNE/Domain/Services/ExerciseFormVideoAnalyzer.swift
  - DUNE/Data/Services/ExerciseFormVideoService.swift
  - DUNE/Data/Services/PostureCaptureService.swift
  - DUNE/Data/Persistence/ExerciseFormReportStore.swift
  - DUNE/Presentation/Posture/ExerciseFormReportView.swift
  - DUNE/Presentation/Posture/FormRepReplayView.swift
related_solutions:
  - docs/solutions/architecture/2026-03-16-posture-orientation-coordinate-contract.md
  - docs/solutions/architecture/2026-03-16-realtime-dual-pipeline-posture.md
---

# 운동 세트 분석과 리플레이

## Problem

실시간 자세 분석의 각도와 반복 카운트가 화면을 닫으면 사라졌다. 세트의 반복별 속도·각도·템포를 검토하거나 운동 기록과 함께 다시 볼 수 없었다. 전면 미러링, 관절 가림과 부정확한 시간축은 영상에서 계산하는 실제 수치를 불안정하게 만드는 원인이었다.

## Solution

| 파일 | 변경 |
|---|---|
| ExerciseFormVideoAnalyzer | 실제 영상 타임스탬프와 종횡비에서 반복 경계, 운동별 각도, 템포, 점수와 관절 가용성을 계산한다. 프레스의 딥과 팔 잠금은 별도 항목으로 측정한다. |
| ExerciseFormVideoService | 영상 트랙을 회전에 맞춰 읽고 순차적으로 관절을 추출한다. 같은 타임스탬프와 추적 실패를 제거한다. 사용자가 제공한 바벨 기준 길이·영역이 있을 때 상대 경로와 속도를 계산한다. |
| PostureCaptureService | 기존 세션의 큐에서 영상 출력을 관리하며 295초·500MiB 상한과 녹화 시작·완료·취소 시 파일 수명을 제어한다. |
| ExerciseFormReportStore | UUID별 로컬 패키지, 원자적 저장 및 교체, 옵션 영상 보존, 운동·세트 ID 링크를 제공한다. 저장 작업은 메인 액터 바깥에서 수행한다. |
| ExerciseFormReportView / FormRepReplayView | 세트 요약, 반복 상세·스크럽, 스켈레톤, 이전 세트, 바벨 보정·측정 불가, 분석·영상 저장 선택을 표시한다. |
| WatchSessionManager / WatchConnectivityManager | 실제 연결 상태와 요청 응답에 따라 iPhone의 폼 분석 진입을 제공한다. |

영상 샘플에서 얻은 좌표와 시간을 그대로 저장하고, 재생 시 선택된 반복의 시간과 원본 영상 영역을 기준으로 표시한다. 관절 가림, 물체 추적 소실과 미보정 속도는 값이 없는 상태로 유지한다. 운동 종류와 영상 품질에 따라 점수와 측정 항목의 가용성이 달라진다. 저장된 운동 폼 분석과 선택 영상은 단말에 보존하며 기존 SwiftData 운동 스키마는 유지한다.

## Prevention

- 상체와 하체 측정에 좌우 관절을 혼합하지 않는다. 불완전한 반복, 중복 시간과 손실된 추적을 점수 및 속도에 포함하지 않는다.
- 영상 보존을 끈 분석도 재생 상세에서 열 수 있어야 한다. 오래된 분석의 보정값·점수가 누락된 경우 디코딩한다.
- 캡처 시작 오류, 녹화 취소, 비디오 가져오기 취소, 백그라운드 전환 경로에서 소유 임시 파일과 continuation을 해제한다.
- 시뮬레이터에서 Vision 요청이 실패하는 환경에서는 실제 AVAsset 디코딩과 PTS를 주입형 검출기로 검증한다. DEBUG 합성 자세로 실제 UI를 열고 기기 카메라의 물리적 정확도는 별도로 확인한다.
- 중첩 시트의 뒤로 가기는 활성 navigation bar에 범위를 지정하고, native toggle을 실제 스위치 위치에서 눌러 값을 readback한다. 가려진 행과 전체 터치 영역은 XCTest 캡처와 AX에서 확인한다.

## Lessons Learned

48개 선택 단위 테스트(분석기·영상 서비스·저장·기존 자세 추적·카메라 서비스)가 최신 main을 통합한 eed588313에서 통과했다. iPhone 10개, iPad 3개, Duo 접힘과 펼침 각 3개, Watch 미연결 상태 1개로 총 20개 선택 UI 경로가 통과했다. 보정 영역 드래그 중 ScrollView가 제스처를 가로채는 문제는 GeometryReader와 일치하는 좌표 영역 및 highPriorityGesture로 교정했다. 실제 UI는 [화면과 기기별 증거](../../design/phone-design-map/actual/exercise-form-coach-2026-12-21/index.html)에 기록한다. Vision의 사람 관절 검출과 실제 바벨 추적 성능은 시뮬레이터의 합성 검출 증거로 대체할 수 없다. 전체 보고서의 프레임을 디코딩하는 목록은 기록이 누적될 때 메모리와 지연 측정을 할 필요가 있다. 이후 가벼운 헤더를 읽고 선택한 보고서만 전체 디코딩하도록 전환할 수 있다.

## 새 기능 공지 후보

- 제목 — 운동 세트의 자세를 다시 확인하세요
- 경로 — 웰니스 → 추가 → 실시간 분석 → 세트 녹화 또는 앨범 → 세트 분석 → 분석 저장
- 요약 — 한 세트의 반복별 점수, 각도와 템포를 확인하고 영상과 함께 다시 볼 수 있어요. 같은 운동의 이전 분석과 비교하고 운동 기록에도 연결할 수 있어요.
- 조건 — 카메라 권한 또는 영상 선택, 지원 운동과 확인 가능한 관절, 선택적 단말 영상 보존이 필요해요. 바벨 속도는 추적 및 기준 길이 보정이 가능할 때 표시돼요.
- 사진 — [촬영·세트 요약·리플레이 원본](../../design/phone-design-map/actual/exercise-form-coach-2026-12-21/index.html). 테스트 영상과 합성 관절로 제작한 실제 앱 화면이다. 출시 버전이 결정되고 물리 카메라 데이터로 공지용 영상을 확인한 후 공개 검수를 진행한다.
