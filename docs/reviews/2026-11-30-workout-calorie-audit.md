---
tags: [review, calories, met, cardio, strength, healthkit, watchos]
date: 2026-11-30
category: review
status: reviewed
---

# 운동별 칼로리 계산 검증

DUNE의 계산식은 현재 입력대로 동작한다. 개선 우선순위는 **활동 칼로리의 정의**, **운동 시간과 휴식의 중복**, **체중 개인화**, **운동별 강도 입력** 순이다. 기준 커밋 `fdea5fee33bb`의 기본 운동 133개를 동일 조건으로 계산했다. 검증 중 같은 작업 폴더에서 관찰한 미커밋 트레드밀 경사 변경은 별도로 실행했다. 운동 생리 기준은 2024 Adult Compendium, 타 앱 동작은 2026-11-30에 확인한 공식 문서, 센서 정확도 판단은 간접열량측정 비교 연구에 근거한다.

[기본 운동 133개 계산표 CSV](2026-11-30-workout-calorie-catalog.csv) · [이 감사 이후의 활동 kcal 구현](../solutions/general/2026-11-30-workout-active-calorie-estimation.md)

후속 구현에서 실제 iPhone 템플릿 진입점은 `TemplateWorkoutContainerView`가 종목마다 새 `WorkoutSessionView`를 생성한다고 확인했다. 아래 템플릿 ViewModel 분석은 기존에 남아 있는 별도 코드 경로에 해당한다. 종목별 시간 중복의 실제 수정 대상은 복합운동이다.

## 기준점

| 기준 | 비교에 쓰는 방법 |
|---|---|
| 간접열량측정 | 같은 운동 구간의 산소 소비량과 이산화탄소 배출량으로 에너지 소모를 추정한다. 순 활동량은 동일 참가자의 안정 시 소모를 같은 길이의 구간에서 빼서 비교한다. 고강도 근력은 무산소 기여와 세트 사이 회복이 커질 수 있으므로, 검증 프로토콜에 측정 구간과 산소·젖산 측정 방법을 적는다. [근력 연구](https://pubmed.ncbi.nlm.nih.gov/20703175/) |
| 2024 Adult Compendium | 19–59세 성인의 운동 조건별 집단 기준이다. 표준 1 MET는 3.5 mL O₂/kg/min이다. 운동 강도·페이스·장비가 맞는 항목을 고른다. 판본에는 문헌 기반 912개와 추정 202개 항목이 있다. [2024 개정 논문](https://pmc.ncbi.nlm.nih.gov/articles/PMC10818145/) · [성인 표](https://pacompendium.com/adult-compendium/) |
| 제품 간 비교 | 활동 kcal과 총 kcal, 이동 시간과 경과 시간, 기기에서 수신한 값과 앱 자체 추정값을 확인한다. Apple의 `activeEnergyBurned`에서 안정 시 소모분을 제외한다. [Apple HealthKit 정의](https://developer.apple.com/documentation/healthkit/hkquantitytypeidentifier/activeenergyburned.md) |

아래 표는 DUNE의 현재 환산 관례인 **1 MET ≈ 1 kcal/kg/h**로 통일했다. 동일 체중·시간의 산식 비교는 총량 `MET × kg × h`, 순 활동량 `max(MET − 1, 0) × kg × h`를 쓰며, 70kg에서 30분 운동하면 둘의 차이는 35 kcal이다. 동일 MET의 순 활동량은 정의 차이만 보여 준다. 다른 강도나 센서를 적용한 오차와 개인의 실제 소모량은 별도다.

## DUNE의 기준 커밋 동작

| 기록 경로 | 칼로리와 시간 출처 | 결과 및 확인 사항 |
|---|---|---|
| iPhone 유산소 타이머 | 기본 MET × **고정 70kg** × 일시정지 제외 시간. 레벨 입력을 지원하는 천국의 계단과 일립티컬은 구간별 배율을 시간 가중한다. | 페이스·경사·거리·층수·파워는 칼로리 추정 입력에서 빠져 있다. 로컬에 `met`로 저장하고 HealthKit에는 추정값을 활동 에너지로 쓴다. [계산](../../DUNE/Presentation/Exercise/CardioSession/CardioSessionViewModel.swift) · [저장](../../DUNE/Presentation/Exercise/CardioSession/CardioSessionSummaryView.swift) |
| iPhone 세트 기록·템플릿·복합운동 | 운동 라이브러리 MET × 설정 체중(기본 70kg) × [종목 ViewModel 생성 후 경과 − (완료 세트 수 − 1) × 기본 휴식]. 설정 기본 휴식은 90초다. | 저장된 세트별 수행시간·휴식시간·중량·반복·강도와 계산 시간이 연결되어 있지 않다. 템플릿은 시작 시 모든 종목 모델을 만들고, 복합운동은 그 모델들을 모아서 저장한다. 앞 종목의 시간이 뒤 종목 또는 여러 종목의 칼로리에 들어간다. [계산](../../DUNE/Presentation/Exercise/WorkoutSessionViewModel.swift#L612) · [설정](../../DUNE/Data/Persistence/WorkoutSettingsStore.swift) · [템플릿](../../DUNE/Presentation/Exercise/TemplateWorkoutViewModel.swift#L118) · [복합운동](../../DUNE/Presentation/Exercise/CompoundWorkoutViewModel.swift#L114) |
| Watch 유산소 | Apple `HKLiveWorkoutBuilder`의 활동 에너지 합계를 표시한다. 운동 종료 시 단일 HealthKit 운동을 저장한다. 로컬 요약은 양수일 때 값을 저장한다. | 레벨은 별도 기록한다. 센서 에너지가 없으면 현재 로컬 값은 빈 상태다. [수집](../../DUNEWatch/Managers/WorkoutManager.swift) · [요약 저장](../../DUNEWatch/Views/SessionSummaryView.swift#L734) |
| Watch 근력 템플릿 | 양수인 Watch 활동 에너지를 우선하며, 없으면 완료 종목의 단순 평균 MET와 70kg, 추정 휴식시간으로 세션 값을 계산한다. | 세션 kcal과 시간을 완료 종목 수로 균등 분할한다. 예를 들어 벤치프레스와 데드리프트의 세션 합이 200 kcal이면 각각 100 kcal가 배정된다. 종목별 수행시간이나 센서 kcal이 이 배분에 반영되지 않는다. 세션 HealthKit 레코드를 폐기하고 분할 기록을 만든다. [배분](../../DUNEWatch/Views/SessionSummaryView.swift#L598) · [원본 처리](../../DUNEWatch/Managers/WorkoutManager.swift) · [HealthKit 쓰기](../../DUNEWatch/Managers/WatchWorkoutWriter.swift#L60) |
| HealthKit 가져오기 및 기존 기록 | 운동에 연결된 `activeEnergyBurned` 통계를 읽는다. 로컬 `bestCalories`는 실제 저장 소스에 해당하는 필드를 읽는다. 일부 구형 세트 기록은 70kg과 현재 휴식 설정으로 백필된다. | HealthKit에 있는 값에는 기기 값과 타 앱 추정값이 모두 들어올 수 있다. DUNE 자체 MET를 HealthKit로 내보냈다가 다시 읽은 경우도 같은 활동 필드다. [가져오기](../../DUNE/Data/HealthKit/WorkoutQueryService.swift) · [내보내기](../../DUNE/Data/HealthKit/WorkoutWriteService.swift) · [소스 선택](../../DUNE/Data/Persistence/Models/ExerciseRecord.swift) · [백필](../../DUNE/Data/Services/CalorieBackfillMigration.swift) |
| 사용자 추가 운동 | 생성 화면은 별도의 MET를 지정하지 않아 모델의 기본값 3.5를 사용한다. | 사용자 추가 운동을 같은 3.5 MET로 취급하면 격한 유산소와 가벼운 유연성 운동에도 동일 값이 적용된다. 분류·강도를 확인할 수 있는 경우에만 대응하는 기준을 선택한다. [생성](../../DUNE/Presentation/Exercise/Components/CreateCustomExerciseView.swift#L217) · [모델](../../DUNE/Data/Persistence/Models/CustomExercise.swift#L20) |

### 작업 중인 트레드밀 경사 모델

작업 폴더에서 관찰한 미커밋 `TreadmillInclineTracker` 사본을 실제 Swift로 컴파일해 11개 사례를 통과했다. 이 모델은 실내 걷기·달리기의 거리와 경사 이력에 체중을 적용해 안정분을 뺀 kcal을 계산한다. 70kg·30분·경사 0% / 5% / 10%에서 **걷기 5km/h는 87.5 / 166.25 / 245 kcal**, **달리기 10km/h는 350 / 428.75 / 507.5 kcal**였다. 거리 또는 경사가 없으면 모델은 계산값을 만들지 않는다. [걷기 ACSM 식 검증](https://pmc.ncbi.nlm.nih.gov/articles/PMC7896743/)

관찰 시점의 iPhone 경로는 경사 추정값이 생기면 이를 쓰고, 값이 없으면 기존 70kg MET 경로를 탄다. 따라서 정상 계산과 데이터 누락 시의 에너지 정의를 맞추는 작업이 남는다. Watch에도 경사 추정 속성이 추가되는 것을 확인했다. 변경 중인 코드의 통합 빌드, 실기기 화면, HealthKit 저장과 재수입은 이번 검증 범위 밖이다. 경사 모델의 입력 범위 0–40%가 모두 문헌으로 검증된 것으로 해석하기도 어렵다.

## 유산소 운동별 비교

70kg, 30분, 일시정지 없음. DUNE은 iPhone의 기본 MET 결과이며, 장비 레벨은 입력하지 않았다. 기준 kcal은 각 상황의 **순 활동량**이다. 실제 계단은 HealthKit에서 천국의 계단과 다른 운동 유형이다. [DUNE 카탈로그](../../DUNE/Data/Resources/exercises.json) · [HealthKit 운동 유형 매핑](../../DUNE/Data/HealthKit/WorkoutActivityType+HealthKit.swift#L179)

| 운동 | DUNE MET / kcal | Compendium 조건별 MET → 활동 kcal | 개선 방향 및 타 앱 사례 |
|---|---:|---|---|
| 걷기 | 3.5 / 122.5 | 평지 2.5mph `17170` 3.0 → 70, 보통 `17190` 3.8 → 98, 빠르게 `17200` 4.8 → 133 | 속도와 경사를 구간별 적용. 실내는 트레드밀 속도·경사를 우선. Strava는 걷기 자체 추정을 지원한다. [기준](https://pacompendium.com/walking/) · [Strava](https://support.strava.com/en-us/articles/15402159-how-does-strava-calculate-calories) |
| 달리기 | 8.3 / 290.5 | 4–4.2mph `12028` 6.5 → 192.5, 6–6.3mph `12050` 9.3 → 290.5, 7mph `12070` 11.0 → 350 | 속도·경사·이동시간을 적용. DUNE 값이 6mph 부근의 활동 기준과 같아지는 것은 총량과 활동량의 차이가 상쇄된 결과다. Strava는 경사 보정 속도·체중·이동시간 사용. [기준](https://pacompendium.com/running/) · [Strava](https://support.strava.com/en-us/articles/15402159-how-does-strava-calculate-calories) |
| 야외 자전거 | 7.5 / 262.5 | 느긋하게 `01010` 4.0 → 105, 보통 자율 속도 `01016` 7.0 → 210, 14–15.9mph `01040` 10.0 → 315 | 파워미터 우선. 파워가 없으면 속도·경사·전기보조 조건이 맞는 보수적 구간. Strava는 파워와 효율 계수를 사용한다. [기준](https://pacompendium.com/bicycling/) · [Strava 파워](https://support.strava.com/en-us/articles/15401944-how-to-get-power-for-your-rides) |
| 실내 자전거 | 7.0 / 245 | 50W `01214` 4.0 → 105, 101–125W `01224` 6.8 → 203, 151–199W `01232` 10.3 → 325.5 | 파워와 시간 우선. 기기 간 가상 거리는 강도 보조 정보로만 사용. Apple Watch는 호환되는 실내 자전거와 데이터를 연동한다. [기준](https://pacompendium.com/bicycling/) · [Apple 운동 앱](https://support.apple.com/en-mide/guide/watch/apd4edc9bc20/watchos) |
| 수영 | 6.0 / 210 | 느린 자유형 `18240` 5.8 → 168, 중간 크롤 `18290` 8.0 → 245, 빠른 자유형 `18230` 9.8 → 308 | 영법·랩 페이스·실제 수영 구간 적용. Garmin은 수영용 계산 또는 기기·센서 조건에 따라 Firstbeat를 사용한다고 문서화한다. [기준](https://pacompendium.com/water-activities/) · [Garmin 수영](https://support.garmin.com/en-US/?faq=u2osOnTW2x7prnX2hnRst6) |
| 등산 | 6.0 / 210 | 느린 무부하 `17081` 3.8 → 98, 일반 크로스컨트리 `17080` 6.0 → 175, 데이팩 도보 `17012` 7.8 → 238 | 경사·이동시간, 확보 가능한 경우 배낭 하중을 반영. 오르막과 내리막을 같은 강도로 놓지 않는다. Strava는 하이킹 자체 추정을 지원한다. [기준](https://pacompendium.com/walking/) · [Strava](https://support.strava.com/en-us/articles/15402159-how-does-strava-calculate-calories) |
| 로잉머신 | 7.0 / 245 | <100W `02071` 5.0 → 140, 100–149W `02072` 7.5 → 227.5, 150–199W `02073` 11.0 → 350, ≥200W `02074` 14.0 → 455 | 에르고미터 와트와 실제 작업 구간을 우선한다. Concept2 PM은 평균 출력 기반 표시값에 체중 보정도 제공한다. [기준](https://pacompendium.com/conditioning-exercise/) · [Concept2 계산기](https://www.concept2.com/training/calorie-calculator) |
| 일립티컬 | 5.0 / 175 | 중강도 `02048` 5.0 → 140, 고강도 `02049` 9.0 → 280 | 장비에서 얻는 출력이 우선이다. 일반 레벨의 배율은 기기별 검증 전까지 사용하지 않는 방향을 검토한다. Apple은 호환 일립티컬과 데이터를 동기화한다. [기준](https://pacompendium.com/conditioning-exercise/) · [Apple 운동 앱](https://support.apple.com/en-mide/guide/watch/apd4edc9bc20/watchos) |
| 천국의 계단 | 9.0 / 315 | 계단형 에르고미터 일반 `02065` 9.3 → 290.5 | 장비에 확인된 계단/분·단 높이·수직 속도와 운동시간을 우선한다. 고정 레벨 사례는 아래에 기록했다. [기준](https://pacompendium.com/conditioning-exercise/) |
| 실제 계단 | 가져온 Watch/HealthKit 활동 kcal | 느리게 `17133` 4.5 → 122.5, 일반 `17131` 6.8 → 203, 빠르게 `17134` 9.3 → 290.5 | 실제 상승·하강과 올라간 수직 거리를 구분한다. Fitbit은 기압과 걸음으로 층수를 추정하며 정지형 계단 운동기구의 층수는 집계하지 않는다고 명시한다. [기준](https://pacompendium.com/walking/) · [Fitbit](https://support.google.com/googlehealth/answer/14237111?hl=en-ME) |
| 줄넘기 | 11.0 / 385 | 느리게 `15552` 8.3 → 255.5, 일반 `02068` 11.0 → 350, 빠르게 `15550` 12.3 → 395.5 | 실제 점프 시간과 분당 점프 수를 반영한다. 일시정지 없이 서 있던 구간 전체에 점프 MET가 적용되는 경우를 재현한다. [기준](https://pacompendium.com/sports/) · [일반 줄넘기](https://pacompendium.com/conditioning-exercise/) |

## 근력·맨몸·HIIT·유연성 비교

아래 DUNE kcal은 운동별 MET를 70kg·30분에 입력한 값이다. 근력·HIIT는 지속 30분을 가정한 산식 노출값이다. 실제 세션의 운동·휴식 구성은 별도로 기록한다. 나머지 개별 종목의 기본값과 동일 MET로 환산한 순 활동량은 CSV에 있다.

| 운동 | DUNE MET / kcal | 비교 기준과 적용 방향 |
|---|---:|---|
| 바벨 스쿼트 · 컨벤셔널 데드리프트 | 각 6.0 / 210 | `02052` 스쿼트·데드리프트 5.0, `02050` 격렬한 웨이트 세션 6.0. 로드와 세트 밀도를 강도 구분에 활용하고, 세션의 실제 운동 구간부터 고친다. [기준](https://pacompendium.com/conditioning-exercise/) |
| 바벨 벤치프레스 · 랫풀다운 · 레그프레스 | 5.0 / 175 · 3.5 / 122.5 · 3.5 / 122.5 | `02054` 일반 복합 웨이트 세션 3.5, `02050` 고강도 6.0을 세션 기준으로 사용. 개별 종목의 kcal은 독립 검증이 부족하다. Hevy·Strong처럼 Watch에서 받아온 세션 합계를 활용한다. [기준](https://pacompendium.com/conditioning-exercise/) · [Hevy](https://www.hevyapp.com/help/calories-burned/) · [Strong](https://help.strongapp.io/article/158-why-is-my-apple-watch-tracking-calories-burned-incorrectly) |
| 푸시업 · 플랭크 · 맨몸 스쿼트 | 3.8 / 133 · 3.0 / 105 · 3.0 / 105 | `02022` 보통 맨몸운동 3.8, `02024` 가벼운 플랭크·코어 2.8, `02056` 일반 맨몸 저항운동 3.0. 수행시간·템포·강도에 맞춰 선택한다. [기준](https://pacompendium.com/conditioning-exercise/) |
| 버피 · 박스 점프 · 배틀로프 · 타바타 | 각 8.0 / 280 | `02210` 보통 인터벌 7.0, `02214` 격렬한 인터벌 11.0은 운동 구성의 기준이다. `02020` 고강도 맨몸운동 7.5는 배틀로프를 예시로 포함한다. 각 동작의 독립 계수로 해석하기보다 인터벌과 회복 시간을 적용한다. [기준](https://pacompendium.com/conditioning-exercise/) |
| 슬레드 푸시 · 메디신볼 슬램 | 7.5 / 262.5 · 8.5 / 297.5 | 검토한 표에서 동일 조건의 직접 항목은 확인하지 못했다. 장비 부하·작업시간·휴식을 기록하고 세션 강도 범위로 표시한다. [비교 기준](https://pacompendium.com/conditioning-exercise/) |
| 요가 · 필라테스 · 스트레칭 | 2.5 / 87.5 · 3.0 / 105 · 2.3 / 80.5 | 일반 요가 `02175` 2.3, 파워 요가 `02160` 4.0, 매트 필라테스 `02103` 1.8, 일반 필라테스 `02105` 2.8, 가벼운 스트레칭 `02101` 2.3. 스타일과 실제 수행 시간을 쓰면 낮은 강도에서 큰 상대 오차를 줄일 수 있다. [기준](https://pacompendium.com/conditioning-exercise/) |
| 폼롤링 · 모빌리티 | 2.0 / 70 · 2.5 / 87.5 | 검토한 표에서 동일 조건의 직접 항목은 확인하지 못했다. 가벼운 스트레칭 2.3은 비교용 근사치다. 준비·유휴 시간을 분리한다. [비교 기준](https://pacompendium.com/conditioning-exercise/) |
| 그 외 HealthKit 운동 유형 | 원본 운동의 활동 kcal | 테니스·구기·댄스·겨울 운동·휠체어 운동 등 가져온 운동은 동일 가져오기 경로를 사용한다. 자체 추정 모델을 추가할 때 종목과 강도에 맞는 기준을 선택한다. [성인 기준](https://pacompendium.com/adult-compendium/) · [휠체어 기준](https://pacompendium.com/adult-wheelchair-users-compendium/) |

## 다른 앱의 공개 계산 방식

| 제품 | 확인한 현재 방식 | DUNE에 적용할 점 |
|---|---|---|
| Apple 운동 · 피트니스 | 운동 유형에 맞는 센서 조합을 쓰고 프로필의 체중·키·나이 등과 보정을 활용한다. Watch는 활동 에너지를 자동으로 기록한다. 세부 운동별 산식과 가중치는 공개 설명에서 확인되지 않는다. | Watch의 활동 추정값은 출처와 함께 보존한다. 호환 운동기구의 데이터나 센서 값이 없을 때 자체 추정 출처를 함께 표시한다. [측정 방식](https://support.apple.com/en-us/105002) · [보정](https://support.apple.com/en-us/105048) |
| Strava | 업로드 파트너가 제공한 kcal을 우선한다. 자체 계산은 자전거·달리기·걷기·하이킹으로 제한한다. 자전거는 파워와 효율, 달리기는 경사 보정 속도·체중·이동시간을 사용한다. | 충분한 입력이 있는 운동부터 자체 모델을 적용한다. 파트너 값을 자체 모델로 덮거나 합산하는 경로를 피한다. [Strava 도움말](https://support.strava.com/en-us/articles/15402159-how-does-strava-calculate-calories) |
| Garmin Connect · Fitbit | Garmin의 운동 `Activity Calories`는 해당 운동 구간의 활동분과 안정분을 포함한다. Fitbit 기기 기본 칼로리는 하루 총량이며 BMR과 활동 데이터, 지원 기기에서는 심박이 들어간다. | 이름이 비슷한 수치도 비교 대상 구간과 에너지 정의를 함께 저장한다. [Garmin 용어](https://support.garmin.com/en-CA/?faq=lkl4cwCLlK7ox362uGQEV7) · [Fitbit 공식 계산 설명](https://support.google.com/googlehealth/answer/14237111?hl=en-ME) |
| Hevy · Strong | Hevy iPhone은 Apple 건강 연동에서 대략적인 근력 추정을 전송하며 Watch 연동 값은 Apple Health가 계산한다. Strong Watch도 Apple API를 사용하고 iPhone 단독은 Apple의 휴대폰 모션 추정을 사용한다고 설명한다. | 근력에서 우선 제공할 kcal은 세션 전체다. 종목 상세의 칼로리가 배분값이면 그 출처를 명시한다. [Hevy](https://www.hevyapp.com/help/calories-burned/) · [Strong](https://help.strongapp.io/article/158-why-is-my-apple-watch-tracking-calories-burned-incorrectly) |
| Concept2 | PM 표시 kcal은 기준 체중 175lb를 가정한다. 공식 계산기는 운동 요약의 평균 kcal/h에 실제 체중을 반영해 보정한다. | 로잉 머신의 원본 표시 kcal과 파워를 구분해 저장한다. 기기 추정의 에너지 정의가 확인되면 같은 구간의 값끼리 비교한다. [공식 계산기](https://www.concept2.com/training/calorie-calculator) · [PM2 계산 근거](https://www.concept2.com/support/monitors/pm2/how-to-use) |

2026년 간접열량측정 연구의 건강한 성인 남성 62명에서 Apple Watch의 평균 차이는 지구력 운동 −32.3 kcal, 근력 운동 −158.3 kcal였다. 성인 남성 70명의 다른 2026년 근력 연구에서는 Apple Watch가 기준보다 평균 +156.24 kcal 높았다. Fitbit의 근력 운동 평균 차이는 각각 −5.16 kcal과 +7.28 kcal이었으나 개인별 일치 범위가 넓었다. 기기·프로토콜에 따라 편향의 방향도 달라져 근력에 고정 보정 계수를 쓰기 어렵다. [지구력·근력 연구](https://doi.org/10.3390/s26082526) · [근력 연구](https://doi.org/10.3390/bioengineering13101099)

2026년 야외 호흡가스 측정 연구에서는 Apple Watch Series 1의 평균 절대 백분율 오차가 야외 걷기 13.3%, 야외 달리기 21.6%였다. 2022년 다른 프로토콜의 Series 6과 Garmin Fenix 6은 야외 걷기에서 각각 19.8%, 32.0%였다. 동일 제품군의 수치도 운동과 검증 조건 단위로 읽는다. [2026년 야외 연구](https://doi.org/10.3389/fdgth.2026.1926837) · [2022년 야외 연구](https://doi.org/10.3389/fphys.2022.995575)

## 우선순위와 재검증 조건

| 순서 | 개선안 | 통과 조건 |
|---|---|---|
| 1 | 내부 계산 결과에 활동/총량과 추정 출처를 정의한다. 총 MET는 안정분을 한 번 빼서 HealthKit 활동 에너지로 쓴다. Watch 원본 활동 kcal은 그대로 보존한다. 과거 MET 기록은 원본 출처와 모델 버전이 확인되는 경우를 대상으로 처리한다. | 70kg·30분·3.5 MET에서 앱 활동값과 HealthKit 저장값이 87.5 kcal로 일치한다. 동일 HealthKit 기록을 재수입하거나 같은 세션을 동기화해도 합산은 한 번이다. 이미 활동값인 Watch 200 kcal은 재차 안정분을 빼지 않는다. |
| 2 | iPhone 템플릿·복합운동은 실제 활성 종목의 수행 구간을 사용하고, 수행·세트 사이 회복·일시정지를 기록한다. Watch 근력은 세션 합계를 우선 저장하고 구간 근거가 있는 경우에만 종목에 배분한다. | 교대·일시정지·종료·초안 복원 시 운동 구간이 겹쳐 계산되지 않는다. 30분에 두 종목을 15분씩 진행한 경우 종목 시간이 각각 15분이며 합계가 30분이다. 분할 kcal 합계는 세션 값과 일치한다. |
| 3 | iPhone 유산소와 Watch의 MET 대체값에 같은 체중 선택 규칙을 쓴다. 세션 시작 시 명시 설정이나 유효한 체중 기록을 가져와 고정하고, 기본 70kg을 사용한 경우 출처로 남긴다. | 동일 세션과 동일 체중은 공통 MET 경로에서 같은 값을 낸다. 50·70·90kg 변화를 반영하며, 권한 거부나 미입력 시에도 결과의 기본 체중 사용 여부가 확인된다. |
| 4 | 걷기·달리기·등산은 속도·경사, 자전거와 로잉은 파워, 천국의 계단은 계단 속도·높이, 수영은 영법·랩 페이스를 사용한다. 일립티컬 레벨을 실제 와트처럼 쓰기 전에 기기별 측정표를 확보한다. 줄넘기·HIIT는 활동/회복 구간을 반영하고, 유연성은 운동 스타일을 사용한다. | 저·중·고강도와 데이터 누락을 운동별로 재생한다. 기준에 포함된 조건에서 입력이 높아지면 합리적으로 추정이 증가하고, 데이터 누락 시 문헌 기반 기본값과 출처가 표시된다. 같은 저항 레벨을 쓰는 서로 다른 장비가 동일 출력이라고 가정하지 않는다. |
| 5 | 동일 참가자의 반복 실측과 동일 운동 파일의 앱별 비교를 진행한다. 기기·OS·앱 버전, 운동 모드, 체중, 신호 수집 범위, 일시정지, 표시 kcal 종류, 원본 파일·앱 제공값을 기록한다. | 같은 구간으로 맞춘 뒤 운동·강도별 평균 편향, 절대오차, Bland–Altman 일치한계, 값 누락률을 집계한다. 사람과 장비를 분리한 검증 표본에서 현 모델 대비 개선을 확인한다. 제품 허용 오차는 실측 반복 변동 폭을 확보한 뒤 정한다. |

## 실행 결과

- macOS의 임시 Swift Package에서 저장소 원본 `CalorieEstimationService.swift`, `CardioSecondaryUnit.swift`와 기존 `CalorieEstimationTests.swift`를 컴파일했다. 기존 Swift Testing **12/12 통과**. 같은 원본 모듈을 호출하는 검증 실행기로 실제 `exercises.json`의 **133/133**을 계산했고 ID 고유성, 1 MET 차이, 체중, 휴식 및 장비 레벨 경계값을 단언했다. [기존 테스트](../../DUNETests/CalorieEstimationTests.swift) · [실행 결과 CSV](2026-11-30-workout-calorie-catalog.csv)
- 카탈로그 수량은 근력 88, 맨몸 24, 유산소 10, HIIT 6, 유연성 5다. CSV의 `dune_gross_kcal_70kg_30min`은 원본 산식의 연속 30분 결과이며 `same_met_net_kcal_70kg_30min`은 같은 입력의 순 활동량 근사치다. 이 두 열의 차이는 133개 모두 35 kcal였다.
- 달리기 8.3 MET·30분에 체중 50/70/90kg을 넣으면 **207.5 / 290.5 / 373.5 kcal**다. 기준 커밋의 iPhone 유산소는 이 세 사람 모두에게 290.5 kcal을 계산한다. 이 차이는 체중만 바꾼 결과다.
- 천국의 계단 레벨 미설정/1/5/10/20은 **315 / 157.5 / 315 / 630 / 630 kcal**이며 일립티컬은 **175 / 87.5 / 175 / 350 / 350 kcal**다. 계단 레벨 2와 10을 각각 15분 적용하면 **393.75 kcal**다. 이 배율은 레벨 1–2에서 0.5배, 10–20에서 2배로 고정된다. [배율 구현](../../DUNE/Domain/Models/CardioSecondaryUnit.swift#L125)
- 운동 시간 30분, 각 2세트를 수행한 벤치프레스와 데드리프트에 두 종목이 공통 시작시간을 쓰는 현재 호출부와 기본 휴식 90초를 대입하면 총 **365.75 kcal**다. 각 15분으로 계산하면 같은 산식의 합은 **173.25 kcal**다. 3분 세션에 세트 3개와 기본 휴식을 적용하면 활동 시간이 0이 되어 추정값이 비어 있다. 수치는 실행한 산식으로 확인했고 iPhone ViewModel의 구간 전달·HealthKit 저장은 코드에서 확인했다.
- 음수 휴식은 계산 함수에서 통과한다. 6 MET·70kg·10분에서 휴식 −60초를 주면 77 kcal로 증가한다. 검토한 현 호출부는 0 이상을 전달한다. 설정의 체중 범위는 500kg을 포함하고 계산 서비스는 500kg을 거른다. [입력 처리](../../DUNE/Domain/UseCases/CalorieEstimationService.swift) · [설정 범위](../../DUNE/Data/Persistence/WorkoutSettingsStore.swift)
- 제품별 실제 동일 세션 기록과 사용자 개인 기록, HealthKit 저장소 readback, DUNE 자체 추정의 생리학적 정확도는 이번에 측정하지 않았다. 타 앱의 개별 kcal과 사용자 본인의 실제 오차는 위 실측이 필요하다.
