---
tags: [workout, sf-symbols, exercise, equipment, watchos, asset-catalog]
category: architecture
date: 2026-12-21
status: implemented
related_files:
  - DUNE/Presentation/Shared/Extensions/WorkoutSymbolCatalog.swift
  - DUNE/Presentation/Shared/Components/WorkoutSymbolView.swift
  - DUNE/Presentation/Shared/Extensions/WorkoutActivityType+Icon.swift
  - Shared/Resources/WorkoutSymbols.xcassets
  - DUNETests/WorkoutSymbolCatalogTests.swift
related_solutions:
  - ../general/2026-02-23-equipment-svg-asset-migration.md
  - 2026-02-27-watch-equipment-icon-patterns.md
---

# 운동·기구 심볼 단일 카탈로그

## 문제

기존 운동 카드가 기구 중심 PNG를 사용해 벤치프레스·스쿼트·데드리프트가 모두 동일한 바벨을 표시했다. iPhone과 Watch에 서로 다른 기구 이미지 패키지와 fallback switch가 존재했다. 시스템에서 제공하는 정확한 심볼도 일부 기구·종목에 활용하지 못했다.

## 해결

사용자가 승인한 245개 매핑을 공용 Presentation 카탈로그로 적용했다. 133개 기본 운동, 82개 HealthKit 종목, 25개 기구, 5개 부속 기구를 키로 사용한다. 117개 표시 항목에서 94종의 SF Symbols를 재사용하며, 128개 항목 및 하위 OS 대체 원안으로 108개 공유 SVG를 사용한다.

`WorkoutSymbolCatalog.exercise`은 안정적인 운동 ID를 우선 해석한다. 과거 운동과 사용자 정의 운동에는 실제 종목 또는 기구를 사용한다. `equipment`는 장비 정보에 사용되며 기타 기구로 기록된 앱 휠·폼롤러 같은 내장 운동의 부속 기구를 운동 ID로 보완한다. 27.3 신규 시스템 심볼의 14개 매핑에는 27.0~27.2용 템플릿 SVG를 연결했다. WatchConnectivity와 기존 시스템 심볼 문자열 API는 호환되는 SF Symbol 이름을 유지한다.

원본 SVG의 단색 fill/stroke만 asset compiler용 검정으로 정규화했고, 투명한 vector imageset 한 벌을 iOS/watchOS/visionOS가 함께 사용한다. 운동 카드는 공용 뷰에서 운동 심볼로 표시하고 필터와 장비 설명은 기구 심볼을 유지한다. 아이콘은 장식으로 취급해 접근성 이름과 운동명 읽기 기능에 중복을 추가하지 않는다.

## 검증

- 승인 원본 108/108, 매핑 245/245을 원본 데이터와 직접 비교했다.
- 기기 타겟별 `assetutil --info`로 iOS·watchOS의 실제 컴파일된 Assets.car에 각각 108개 네임스페이스 항목이 포함됐는지 확인했다.
- 구형 OS는 강제 가용성 분기 테스트와 대체 이미지 asset 해상도로 확인한다. 현재 전용 시뮬레이터의 실제 runtime은 27.3이다.
- iOS·Watch의 컴파일과 visionOS generic 빌드를 통과했다. 관련 3개 단위 스위트 25개가 iOS 27.3 전용 iPhone 17에서 통과했다. 최종 main 추가 통합에서는 카탈로그와 관련 단위 테스트의 브랜치별 소스 변경이 동일하고 겹치는 운동 UI를 추가 확인했다.
- iPhone 18 Pro Max: 기본 글자 크기 운동 목록→검색→상세와 운동 시작→세트 완료, 최대 글자 크기 목록→상세, 기구 목록 토글 저장·재진입·복구 총 4개 경로 통과. 첫 MAX 테스트는 목록 진입 버튼이 화면 아래에 남아 실패했으며 탐색 횟수 24회로 보완한 해당 테스트만 다시 실행해 통과했다.
- iPad Pro 13형(M5), iPhone Duo 외부 LCD, 내부 LCD: 각각 운동 목록→검색→상세 및 시작→세트 완료 2개 경로 통과. Duo는 외부/내부 활성 디스플레이를 공식 readback으로 실행 전후 확인했다. XCTest가 비활성 패널까지 직접 촬영하면 실패하므로 기존 DuoAudit의 동기화된 호스트 PNG+XCTest AX를 사용했다. 수치 hinge angle은 설치된 Xcode에서 조회할 수 없었다.
- Apple Watch Series 12 46mm: 루틴·최근·선호 카드와 실제 barbell-squat 운동 선택→미리보기→세트 입력/운동 중 2개 경로 통과.
- 실제 디자인맵 W01/W02/W03/W05/W06/W31의 일반 iPhone·iPad·Duo 접힘/펼침, iPhone A20, Watch H01/H02/H03/D01/P01/S04/S01을 새 PNG 및 출처로 갱신했다. 단위·빌드와 실제 화면 캡처의 기기 범위를 기록했다. 다른 아이콘 소비 화면은 이번 실행에서 별도로 촬영하지 않았다.
- 후속 main 운동 평가 변경 통합 뒤 겹친 iPhone W05·W06·W31 시작·진행 경로를 1회 추가 검증해 통과했다. 세 화면의 원본 PNG·AX는 최신 통합 리비전으로 갱신했다.
- 27.0~27.2 실제 런타임 및 실물 기기, visionOS 실제 화면은 미검증이다. 대체 분기와 이미지 해상도는 27.3 단위 테스트로 확인했다.

## 예방

새 운동 또는 기구를 추가할 때 기존 시스템 심볼의 이름과 최소 OS를 먼저 검사하고, 매핑되지 않은 운동 ID/기구 rawValue와 종목 enum이 없는지 단위 테스트로 검증한다. 시스템 심볼이 새 OS에만 제공되면 하위 버전 asset fallback을 함께 작성한다. 새 원안은 공용 네임스페이스 아래 template/vector 속성을 유지한다. 운동 종류와 기구 종류를 각각 표시하는 위치를 구분한다.

컴파일 사전 검사에서 origin/main의 네 개 자동 추출 문자열 자리표시자를 정리했다. 최종 통합 main에 같은 수정이 포함되어 이 브랜치 최종 문자열 diff는 없다. Xcodegen 경로는 기존 검증된 2.45.4로 복구해 표준 프로젝트 후처리를 확인했다.

기능 공지 대상 여부: 기존 운동 탐색 및 기록의 아이콘 일관성 개선이며 신규 기능 안내 화면은 추가하지 않는다.

## 참조

- [운동 심볼 구현 계획](../../plans/2026-12-21-exercise-sf-symbols.md)
- [통합 실제 화면 디자인맵](../../design/phone-design-map/actual/index.html)
