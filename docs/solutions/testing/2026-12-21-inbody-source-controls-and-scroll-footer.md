---
tags: [swiftui, inbody, ui-testing, safe-area, imageio]
category: testing
date: 2026-12-21
severity: important
related_files:
  - DUNE/Presentation/BodyComposition/InBodyImportSheet.swift
  - DUNE/Data/Services/InBodyReportRecognizer.swift
  - DUNEUITests/InBodyImportUITests.swift
---

# 인바디 입력 선택과 하단 버튼 검증

실기기에서 Add Body Record의 모든 선택 버튼에 응답이 없고, UIKit에서 `ScrollPocketCollectorModel` 관찰 갱신이 반복되었다. 이후 Xcode가 `EXC_RESOURCE (RESOURCE_TYPE_MEMORY)`에서 앱을 정지시켰다. 실제 기기의 전체 스택과 메모리 할당 원인은 확인하지 못했다.

기존 UI 테스트는 테스트 전용 합성 보고서를 바로 불러왔기 때문에 사진 선택기, 파일 선택기, 카메라 진입, 직접 입력 터치를 검증하지 않았다.

## 변경

- 선택 행은 전체 폭을 터치할 수 있게 하고 해당 입력 화면을 직접 연다. 선택 단계의 비활성 Continue는 제거한다.
- Form과 후속 작업의 하단 버튼을 VStack의 형제 뷰로 구성한다. 하단 safe-area bar 등록이 화면 상태에 따라 갱신되는 경로를 없앤다. 이는 UIKit 반복 갱신의 가능한 원인에 대한 변경이며 실기기에서 그 원인이 확정되지는 않았다.
- 하단 버튼은 기존 대표 버튼과 같은 Headline, 테마 전경색, 50pt 높이를 사용한다. 빈 입력은 버튼 옆에 오류를 표시한다.
- 사진 미리보기는 ImageIO로 최대 1400px를 디코딩한다. 사진·PDF 입력의 바이트 제한을 미리 검사하고 카메라 페이지의 개수와 누적 바이트를 제한한다.

## 회귀 검증

검증 화면의 존재와 버튼의 활성 여부에 더해 실제 탭 후 나타난 시스템 선택기 또는 입력 화면을 확인한다. 카메라가 없는 시뮬레이터에서는 안내 표시를 검증한다. 직접 입력은 빈 값의 오류, 측정값 입력, 저장 및 통합 이력 진입까지 확인한다. 합성 보고서로 과거 기록 선택과 상세, 추이도 검증한다.

실기기에서는 실제 설정과 기록을 초기화하지 않고 각 입력 방식별 독립 테스트를 사용한다. 이미 확인한 경로를 반복하지 않고 실패한 경로만 실행한다. iPad의 Photos는 사진 접근 안내 닫기와 네이티브 Cancel을 구분해야 한다. Files의 원격 접근성 트리에 닫기 버튼이 없는 경우에는 실제 화면에서 확인한 위치를 터치한 후 직접 입력 화면에 다시 진입해 복귀를 검증했다.

실기기의 메모리 예외 재현 여부와 시뮬레이터 결과는 각각 기록한다.
