---
tags: [inbody, ocr, vision, assessment, regression]
category: testing
date: 2026-12-25
severity: important
related_files:
  - DUNE/Data/Services/InBodyReportParser.swift
  - DUNE/Data/Services/InBodyReportRecognizer.swift
  - DUNE/Presentation/BodyComposition/InBodyImportSheet.swift
  - DUNETests/InBodyReportParserTests.swift
  - DUNEUITests/InBodyImportUITests.swift
---

# 인바디 그래프 수치와 판정 검토

인바디 결과지에서 그래프 눈금과 측정값이 서로 다른 높이에 있다. Vision은 막대 끝을 숫자 앞의 빼기 기호로 읽거나 단위의 위첨자를 누락할 수 있다. 한 줄에 인식된 숫자만 비교하면 눈금을 선택하거나 측정값을 놓치게 된다.

- 눈금이 여러 개 인쇄된 그래프에서는 눈금 아래에 있는 단일 소수 값을 읽는다. 체중과 신장 또는 체지방량으로 검산한 결과와 다르면 그래프를 다시 읽고 확인 대상으로 표시한다. 저장하는 값은 결과지에서 읽은 수치다.
- 복부지방률과 내장지방레벨은 제목 아래 왼쪽의 숫자 위치를 확인한다. 독립된 참고 범위의 신뢰도는 측정값의 신뢰도와 구분한다.
- 부위별 분석 제목의 OCR 오탈자를 허용하고 좌우 표시를 확인한 뒤 부위를 배정한다. 비만 평가의 항목명과 선택지가 하나의 상자로 묶여도 실제 체크 표시를 검사한다.
- 검토 중인 수치는 직접 수정하고 확인하거나 제외한다. 저장 후 상세에서 수정값과 판정을 다시 확인한다.

첨부 결과지의 로컬 Vision 검증에서 측정값 21개와 판정 12개가 원본과 일치했다. 검사 시간의 신뢰도가 낮아 날짜 확인이 필요했다. 테스트와 화면 캡처는 합성 기록을 사용했다. 이번 변경은 기존 결과지 가져오기 오류 수정으로 새 기능 공지 대상에서 제외했다.

인바디 파서와 저장소 단위 테스트 28개가 통과했다. iPhone, iPad, Duo 접힘과 펼침에서 원본 비교, 수치 수정, 제외, 판정 수정과 저장 후 상세 조회를 확인했다. [실제 화면과 출처](../../design/phone-design-map/actual/inbody-review-2026-12-25/index.html)에 기기별 캡처 6장씩을 등록했다. Xcode 27.3은 힌지 각도 조회를 지원하지 않아 테스트 전후 활성 패널과 XCTest 캡처 크기를 대조했다. 펼침 캡처는 패널의 기본 해상도보다 두 축 모두 1픽셀 작다.
