# 계절의 기록 · 미적용 디자인 시안

`../../seasonal-missions-proposal.html`이 조작 가능한 원본이다. 한국어 상태·연도·획득 동작은 합성 데이터이며 앱 기능이나 실제 앱 캡처가 아니다.

- `art.js`: Canvas로 직접 그린 독립 메달 13종. 생성 모델 출력이 아니며 외부 아트·아이콘을 사용하지 않았다. 외곽·금속·양각·에나멜·모티프를 각각 그린다. 연도 각인은 컬렉션 선택에 따른다.
- `catalog.json`: 조사 CSV의 핵심 13종과 배지명·재질 명세.
- `medal-01.png`–`medal-13.png`: 720×720 투명 PNG 원화. 2027 원화이며 2026은 별도 아트로 HTML에서 렌더한다.
- `screens-light.png`, `screens-dark.png`: 미션 상세와 연도 컬렉션 전체 비교.
- `medals-gallery.png`: 13종 원화 전체와 이름·모티프.
- `mobile-mission.png`, `mobile-collection.png`: 390px 모바일 레이아웃.
- `verification.json`: 비표시 WKWebView의 상태 5종, 연도 2종, 상세 13종 및 획득 연결 검증 요약.

검증: `.prohibited` 앱 활성화 정책과 nonpersistent WKWebView에서만 실행했다. 사용자 포그라운드 앱·포커스·입력을 변경하지 않았다. 390/1440px에서 수평 넘침 없음과 JavaScript 오류 0을 확인했다. 최초 sandbox WebKit 프로세스 접근은 제한되어 비표시 실행만 권한 검토 후 수행했다. 새 테마 변경이나 실제 UI 검증을 의미하지 않는다.

## 연도별 독립 에디션

2026 `빛의 정원`은 `art-2026.js`와 `edition-2026.json`의 신규 작품 13종이다. 2027 `계절의 기록` 원안을 보존하면서 실루엣·재질·프레임·중앙 구도를 모두 달리했다. 2026은 실제 운영·획득 이력이 없는 가상 과거 에디션이다.

- `annual-editions-2026-2027.png`: 13쌍 / 26작품 전체 비교.
- `collection-2026.png`, `collection-2027.png`: 연도별 390px 모바일 컬렉션.
- `annual-verification.txt`: 390/1440px 상태 검증 중 1440px 원시 결과. 26개 확대, 연도 유지 미션 이동, 획득 반영, JS 오류 0 및 수평 넘침 0.

## 세계·국가별 통합 컬렉션

`../../regional-missions-proposal.html`에서 2027 세계 공통 13종, 국가·지역 42곳의 연구 후보 59종, 기존 2026 세계 가상 에디션을 탐색한다. 2026 국가별은 아트 미제작 상태로 표시하며 2027 아트를 재사용하지 않는다.

- `regional-catalog.json`: 조사 CSV 59행에 두 아트 담당자의 최종 배지명·소재·상징을 결합한 데이터.
- `regional/<event-id>.png`: 두 Astra 아트 담당자가 제작한 59개 800×800 투명 원화. 아트별 설명과 재현 소스는 같은 폴더의 `asia-pacific-art.*`, `europe-americas-africa-art.*`에 보존한다.
- `regional-comparison-light.png`, `regional-comparison-dark.png`: 세계 공통 / 국가 탐색 / 국가 상세 화면 비교.
- `regional-country-kr.png`, `regional-country-jp.png`, `regional-country-us.png`: 390px 국가별 컬렉션.
- `regional-country-2026.png`: 가상 과거 보관함과 연례 아트 미제작 상태.
- `regional-mission-flow.png`: 한글날 미션 / 기록 확인 중 / 배지 획득과 해당 컬렉션 이동.
- `regional-atlas-asia.png` (28), `regional-atlas-europe.png` (15), `regional-atlas-americas.png` (11), `regional-atlas-africa.png` (3), `regional-atlas-oceania.png` (2): 59개 원화를 모두 담은 대륙별 갤러리.
- `regional-verification.json`, `regional-render-receipts.json`: 비표시 WKWebView 검증과 캡처 receipt.

조작 확인: 세계/국가 탭 전환과 연도 유지, KR/JP/US 배지 수, 국가 검색·대륙 필터·관심 추가/해제, 상태 필터, 59개 배지 확대, 미션 확인→획득→해당 국가·연도 컬렉션 반영. 390/834/1440px에서 JS 오류 및 수평 넘침 0, 국가 아트 로딩 59/59. 2026 국가 뷰에는 2027 배지 이미지가 없는 것을 확인했다. 모든 화면은 합성 시안이며 실제 앱 UI 통과 결과가 아니다.
