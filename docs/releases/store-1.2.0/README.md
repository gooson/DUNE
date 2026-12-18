---
tags: [release, app-store, aso, localization]
date: 2026-12-18
category: release
status: draft
---

# DUNE 1.2.0 App Store 검색 및 상품 페이지

대상은 iOS `1.2.0 (1)`이며 상품 페이지의 실제 화면 자료는 `bb6922667` 기준이다. [1.2.0 변경 내용](../whats-new-media-1.2.0.md)과 실제 화면을 사용했다.

## 제목과 검색어

| App Store 로케일 | 추천 이름 | 추천 부제 |
|---|---|---|
| `ko` | DUNE 듄: 운동 기록과 회복 | 수면·심박·오늘의 컨디션 |
| `en-US` | DUNE: Workout & Recovery | Sleep, HRV & Daily Readiness |
| `ja` | DUNE デューン：筋トレ・運動記録 | 睡眠・回復・毎日のコンディション |
| `es-ES` | DUNE: Entreno y recuperación | Sueño, pulso y estado diario |
| `zh-Hans` | DUNE：健身记录与恢复 | 睡眠、心率与每日状态 |
| `zh-Hant` | DUNE：健身紀錄與恢復 | 睡眠、心率與每日狀態 |

[metadata.json](metadata.json)에 언어별 추천 제목, 대체 제목 2개, 부제, 검색어, 프로모션 문구, 소개, 새 소식, 스크린샷 메시지, 맞춤형 상품 페이지 검색어를 담았다. 이름과 부제 30자, 검색어 UI 100자, 프로모션 170자, 소개 4,000자 한도 안에 있도록 검증했다. `듄`은 한국어 이름에 직접 넣었다. 일본어 이름의 `デューン`은 DUNE의 현지 발음 표기다. 대체 제목은 향후 버전의 이름을 결정할 때 선택할 후보이며 한 로케일에는 한 제목을 등록한다. [Apple 앱 정보](https://developer.apple.com/help/app-store-connect/reference/app-information/app-and-compliance-information) · [Apple 버전 정보](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information/)

2026-12-18 한국 스토어 공개 검색 API의 `entity=software`, `limit=100` 기준으로 `듄` 검색 결과 79개 중 48번째, `DUNE` 검색 결과 98개 중 3번째에 앱 ID 6759668686이 나타났다. `운동 기록` 검색 결과 89개에는 앱이 포함되지 않았다. 공개 API의 순간 표본으로 기기 App Store의 개인별 순위나 검색량을 측정한 결과는 아니다. 최신 제목 승인 및 색인 이후 동일한 질의를 비교한다. [듄 공개 API 검색](https://itunes.apple.com/search?term=%EB%93%84&country=kr&entity=software&limit=100)

앱 상품 페이지의 공식 로케일은 영어 미국, 한국어, 일본어, 스페인어 스페인, 중국어 간체 및 번체를 기본으로 준비했다. 이번 소스의 실제 문자열 카탈로그는 영어·한국어·일본어의 UI 번역을 제공한다. 나머지 시장에는 현지어 상품 페이지와 영어 앱 화면을 사용하며 소개에 현재 UI 지원 언어를 표시했다. [App Store 로케일](https://developer.apple.com/help/app-store-connect/reference/app-information/app-store-localizations) · [앱 문자열 카탈로그](../../../Shared/Resources/Localizable.xcstrings)

## 스크린샷 방향

| 순서 | 메시지 | 사용 화면 |
|---:|---|---|
| 1 | 오늘의 컨디션 | Today 상태 및 추세 |
| 2 | 하루의 흐름 | 24시간 타임라인 |
| 3 | 운동 준비도 | 준비도 점수와 측정 요인 |
| 4 | 근육별 회복과 운동량 | 근육 지도 |
| 5 | 수면과 건강 | 웰니스 지표 |
| 6 | 일상 습관 | 라이프 기록 |

6개 언어의 마케팅 메시지와 실제 앱 캡처를 4개 화면 형태에 적용한다. iPhone Dynamic Island 중형 `1206×2622`, 13형 iPad `2064×2752`, Duo 외부 `1398×2034`, Duo 내부 가로 `2853×2007` JPEG를 제공한다. Watch의 `416×496` 실제 화면은 별도로 참조한다. 실제 앱 화면의 종횡비와 전체 프레임을 유지한다. 기존 기능 통합 시 촬영한 자료는 출처를 표시하고, 새 빌드에서 재촬영한 자료는 별도 표기한다. 화면 번역이 없는 경우 마케팅 이미지에도 영어 UI를 표시한다고 명시한다. [Apple 스크린샷 규격](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications) · [실제 화면 디자인맵](../../design/phone-design-map/actual/index.html)

## 맞춤형 상품 페이지

| 이름 | 검색 의도 | 첫 노출 순서 |
|---|---|---|
| Training | 근력, 러닝, 운동일지, 근육 지도 | 3 → 4 → 1 → 2 → 5 → 6 |
| Recovery | 준비도, 수면 및 HRV | 1 → 3 → 5 → 2 → 4 → 6 |
| Habits | 습관, 물과 커피 | 6 → 2 → 1 → 5 → 3 → 4 |

각 로케일의 `pageKeywords`를 사용하고 페이지 간 키워드를 중복 배정하지 않는다. 맞춤형 상품 페이지 키워드는 Apple의 승인된 버전 필드와 연결할 수 있으며 승인 및 공개된 뒤 검색에 표시된다. [Apple 맞춤형 상품 페이지](https://developer.apple.com/help/app-store-connect/create-custom-product-pages/configure-multiple-product-page-versions)

## 검증과 반영 범위

- 키워드는 현재 실제 기능과 일치하도록 선택했다. 다운로드 전환율이나 키워드별 검색량은 실제 운영 데이터가 축적된 후 비교한다.
- App Store Connect 앱 ID 6759668686의 편집 가능한 iOS 1.2.0 버전에 제목·부제 및 버전 메타데이터를 반영하고 저장한 값을 다시 읽어 확인한다. 실제 심사 제출 전 선택된 빌드와 언어별 이미지 상태를 확인한다.
- 스크린샷은 Apple의 Asset Library에서 업로드·처리를 확인한 후 상품 페이지 배치와 순서를 검증한다. [Apple Asset Library API](https://developer.apple.com/documentation/appstoreconnectapi/app-asset-library)

## 2026-12-18 제작 결과

- 스토어용 JPEG 144장(6개 로케일 × 4개 기기 형태 × 6장)과 한국어 Watch 원본 PNG 3장을 준비했다. 모든 이미지의 크기와 알파 채널 유무를 검사했다. JPEG는 전부 알파 채널이 없다.
- 한국어 24장 중 실제 한국어 UI 17장, 영어 UI 7장을 사용했다. 영어 24장은 영어 UI로 구성했다. 일본어·스페인어·중국어 간체·번체는 현지어 문구와 영어 UI를 사용한 24장씩이며, 해당 이미지에 화면 언어를 표시했다. 일본어 실제 UI를 촬영하면 해당 원본으로 교체할 수 있다.
- 1.2.0 작업 시점의 실제 디자인맵 PNG를 활용했다. 새 현지화 전용 캡처는 최초 `xcodegen` 미설치, 컴파일 단계의 캡처용 테스트 격리 오류를 수정한 뒤 저장소 시뮬레이터 잠금 대기 60초가 두 번 만료되어 완료하지 못했다. 현재 작업을 위해 임시 변경했던 UI 테스트와 생성 실행기는 되돌렸다. 앱 자체의 UI나 번역 카탈로그에는 변경이 없다.
- `screenshots-manifest.json`은 각 카드의 기기 규격, UI 언어, 원본 파일, SHA-256을 기록한다. 별도 제출 패키지 `DUNE-1.2.0-ASO.zip`의 `index.html`에서 언어별/기기별 모든 이미지를 확인할 수 있다.

## App Store Connect 1.2.0 초안 저장

2026-12-18 새 iOS `1.2.0` 버전 초안을 만들었다. 기존 1.1.1 출시 상태 및 저작권·출시 방식을 확인하고 이어서 사용했다. Apple API에서 6개 로케일의 앱 이름·부제와 4개의 버전 메타데이터 필드(설명, 키워드, 프로모션 문구, 새 소식)를 모두 저장했고, 36개 값이 `metadata.json`과 정확히 일치함을 재조회했다. 기존 공개 버전의 제목과 로케일은 보존됐다.

추가로 iPhone 대형 `1320×2868` 스토어 카드 36장을 렌더링해 기존 실제 화면 기준의 대형 디스플레이 마케팅 자료도 준비했다. Apple의 실시간 Asset Library 규격에서 Duo 외부와 내부 이미지가 같은 10장 한도 그룹을 공유함을 확인했다. 가로와 세로에서 각각 5장을 선택하며, 전 기기 그룹을 합산한 실제 배치는 다음 검증 결과에 기록한다.

최종 App Store Connect 조회에서 6개 로케일의 36개 메타데이터 필드와 신규 이미지 170장이 모두 일치했다. 전체 화면 배치 176개는 `ACTIVE`로 표시됐다. 제출 준비 초안의 상태는 `PREPARE_FOR_SUBMISSION`이며 빌드는 아직 연결되지 않았다.

| 로케일 | iPhone 중형 | iPhone 대형 | iPad 13형 | Duo | Watch | 합계 |
|---|---:|---:|---:|---:|---:|---:|
| 한국어 | 6 | 6 | 6 | 10 | 3 | 31 |
| 영어 | 6 | 6 | 6 | 10 | 1 | 29 |
| 일본어 | 6 | 6 | 6 | 10 | 1 | 29 |
| 스페인어 | 6 | 6 | 6 | 10 | 1 | 29 |
| 중국어 간체 | 6 | 6 | 6 | 10 | 1 | 29 |
| 중국어 번체 | 6 | 6 | 6 | 10 | 1 | 29 |

Duo는 외부 5장과 내부 5장이다. Watch는 한국어 신규 2장과 기존 한국어 1장, 다른 로케일에 기존 영어 1장씩을 배치했다. 최신 기능 통합 캡처와 현지화 영어 UI 표기 조건은 앞 절과 같다. 전체 180장 마케팅 카드 및 Watch 참고 3장 중 Apple 최종 규격과 화면 선택에 따라 신규 170개를 올렸다. 기존 버전의 공개 정보와 기존 Asset Library 파일은 보존했다. 제출 및 공개는 이후 1.2.0 빌드에 연결해야 한다.

## 설치 앱 이름과 동의어

iOS 앱과 Watch 앱의 `Info.plist`에 Apple의 `INAlternativeAppNames`와 `CFBundleSpokenName`을 등록했다. 각기 6개 언어·최대 3개씩의 앱 이름 동의어를 `InfoPlist.xcstrings`에 등록했으며 기존 App Intents의 `.applicationName`과 연결되는 Apple 시스템 검색과 Siri 단축어를 위한 설정이다. 한국어 표시 이름은 `DUNE 듄`, 일본어는 `DUNE デューン`이다. 기존 DUNE 브랜드를 포함하며 Siri 발음도 현지어로 지정했다. [Apple App Shortcuts 앱 이름 동의어](https://developer.apple.com/videos/play/wwdc2023/10193/) · [Apple Info.plist 대체 이름](https://developer.apple.com/documentation/sirikit/specifying-synonyms-for-your-app-name)

iOS와 Watch 시뮬레이터용 앱 번들 빌드(`.xcodebuild/app-name-alias-build.log`)가 통과했고 생성된 두 번들의 `Info.plist`와 6개 언어의 `InfoPlist.strings`에서 모든 동의어를 읽어 값 일치를 확인했다. 문자열 카탈로그 포맷과 수동 관리 상태도 확인했다. 한국어 시스템 언어의 전용 iPhone 18 Pro 시뮬레이터에서 홈 화면 검색을 열고 `듄`을 입력했다. Spotlight의 가장 연관성 높은 항목 첫 번째에 `DUNE 듄` 앱 아이콘이 나타났으며, 해당 아이콘을 눌러 설치한 DUNE 앱이 열리는 것도 확인했다. `InstalledAppSearchUITests/testKoreanAppNameOpensDUNEFromSpotlight` 1개 테스트가 통과했다. 실제 기기의 Siri 음성 호출 검증과 출시용 빌드·심사·공개는 남아 있다. 출시용 빌드 및 심사는 사용자 진행 범위다.

## 검색 키워드 입력 용량 재조정

App Store Connect 한국어 편집 화면의 남은 글자 수와 실제 API 동작을 비교했다. 초기 Apple 문서의 100바이트 기준 대신 실시간 서버가 허용하는 100자의 검색어를 한국어·영어·일본어·스페인어·중국어 간체·번체에 각각 입력했다. 6개 로케일의 정확한 문자열 100자 저장 및 서버 재조회를 완료했다. UTF-8 바이트 수가 100을 초과하는 한국어와 중국어도 서버에서 전체 문자열을 반환했다. `metadata.json`에는 검증한 최종 검색어만 기록했다.

## 2026-12-19 개발본 기준 새 소식 초안 변경

`fb39647ea`까지 병합된 1.2.0 기능을 확인하고 `metadata.json`의 6개 로케일 `whatsNew` 초안을 갱신했다. 상품 페이지 캡처 및 기존 저장·조회 기록은 당시 출처를 유지한다. 이번 수정의 스토어 새 소식 문구는 저장소 초안이며 App Store Connect의 1.2.0 버전 정보는 따로 갱신해야 한다. [앱 공지 및 원본 화면](../whats-new-media-1.2.0.md)
