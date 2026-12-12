"use strict";

const iconPaths = {
  today: "M8 5H5v16h14V5h-3M9 4a3 3 0 0 1 6 0v2H9z M7 11h10M7 15h7",
  activity: "M13 2c1 5-2 5-2 9-2-1-2-3-2-4-3 4-5 6-5 9a8 7 0 0 0 16-1c0-4-3-7-7-13z M12 15c-4 3-2 6 0 6s4-3 0-6",
  wellness: "M20 4c-8-1-15 3-15 9a6 6 0 0 0 6 6c5 0 9-5 9-15z M3 22l11-11",
  life: "M3 6l2 2 4-4M12 6h9M7 13a2 2 0 1 0 0 .1M12 13h9M7 20a2 2 0 1 0 0 .1M12 20h9",
  back: "M15 6l-6 6 6 6", next: "M9 6l6 6-6 6", close: "M6 6l12 12M18 6L6 18",
  moon: "M20 15a8 8 0 1 1-10-10c-1 6 4 11 10 10z M17 3v5M14.5 5.5h5M21 9v3M19.5 10.5h3",
  heart: "M12 20 4 12C-1 6 7 1 12 7c5-6 13-1 8 5z",
  wave: "M2 12h5l2-5 4 11 2-6h7",
  chart: "M4 4v16h17M5 15l5-5 4 2 6-7",
  calendar: "M3 5h18v16H3zM3 10h18M7 3v4M17 3v4M7 14h2m3 0h2m3 0h1M7 17h2m3 0h2",
  clock: "M22 12a10 10 0 1 0 0 .1M12 6v6l4 3",
  history: "M3 12a9 9 0 1 1 2 6M3 6v6h6M12 7v5l4 3",
  run: "M18 4a2 2 0 1 0 0 .1M8 9l4-3 4 3 3 3h3M14 9l-4 6-5 6M10 14l6 2-1 5",
  stairs: "M3 20h6v-5h5v-5h6V5h2M4 15l8-8m-5 0h5v5",
  lift: "M8 12h8M4 7v10m4-12v14m8-14v14m4-12v10M2 12h2m16 0h2",
  check: "M5 12l4 4 10-10",
  plus: "M5 12h14M12 5v14",
  device: "M5 5h14v14H5zM8 5V2m8 0v3M8 19v3m8 0v-3M9 13l2-4 2 6 2-3",
  compare: "M6 3v18m6-13v13m6-16v16",
  layers: "M12 3l9 5-9 5-9-5zM3 12l9 5 9-5M3 16l9 5 9-5",
  recycle: "M7 7l3-4 4 7m-4 0h4V6M18 12l3 5h-8m2-3-3 3 3 3M9 20H4l4-7m-4 1 4-1 1 4",
  trash: "M4 6h16M6 6l1 15h10l1-15M9 6V3h6v3M10 10v7m4-7v7",
  book: "M3 4c4 0 7 1 9 3 2-2 5-3 9-3v14c-4 0-7 1-9 3-2-2-5-3-9-3zM12 7v14",
  code: "M8 6l-6 6 6 6m8-12 6 6-6 6M14 3l-4 18",
  dot: "M14 12a2 2 0 1 0 0 .1",
  empty: "M4 5h16v14H4zM6 14h4l1 2h2l1-2h4",
  filter: "M4 7h16M7 12h10m-7 5h4",
};
const presets = {
  today: { owner:"today", name:"오늘 브리핑", attach:9, icon:"today", states:{ normal:"첨부 기준 · 수면 기록 있음", missing:"수면 기록 없음", planned:"예정 운동 있음" }, direction:"수면 12분 차이를 첫 문장으로 읽고, 측정 근거와 하루 기록에 바로 닿습니다.", notes:["수면·안정시 심박수는 같은 숫자 위계로 배치", "기록 카드는 시각과 이벤트를 함께 표시", "컨디션과 회복 카드의 기존 흐름 안에 배치"] },
  evidence: { owner:"today", name:"측정 근거", attach:10, icon:"wave", states:{ normal:"첨부 기준 · 측정 있음", missing:"일부 지표 누락", empty:"측정 기록 없음" }, direction:"당일 수면과 14일 평균을 한 쌍으로 놓아 브리핑의 출처를 바로 읽습니다.", notes:["평균에 쓰인 10일과 실제 측정 시각 표시", "HRV·안정시 심박수는 같은 줄 형식으로 배치", "항목별 측정 출처 연결"] },
  timeline: { owner:"today", name:"하루 타임라인", attach:11, icon:"history", states:{ normal:"첨부 기준 · 시각·합계 혼재", more:"시각 기록 여러 건", empty:"기록 없음" }, direction:"시각이 있는 기록을 세로 시간축에 놓고, 하루 합계는 한 목록에 모읍니다.", notes:["시간 → 사건 → 값 순으로 정렬", "시각 미기록 습관에는 완료·횟수 표시", "수면과 습관의 원래 상세로 연결"] },
  menu: { owner:"activity", name:"운동 메뉴", attach:7, icon:"activity", states:{ normal:"오늘 계획 없음", planned:"오늘 계획 있음", rest:"휴식일" }, direction:"오늘 계획을 대표 카드로 제시하고, 세 가지 탐색 경로를 한 목록에서 선택합니다.", notes:["오늘 계획·주간 계획·시간 탐색·최근 운동", "훈련 캘린더를 같은 테마 표면으로 연결", "예정·미정·휴식을 첫 카드에 반영"] },
  calendar: { owner:"activity", name:"훈련 캘린더", attach:8, icon:"calendar", states:{ normal:"첨부 기준 · 미정인 날", planned:"예정 운동", rest:"휴식일", recorded:"기록이 있는 날" }, direction:"날짜를 고르면 계획과 기록이 같은 화면에서 이어집니다.", notes:["주간·월간 전환, 이전·다음 기간 이동", "운동 추가와 휴식 지정·해제", "계획·실제 기록·휴식에 각자 모양과 색상 부여"] },
  workouts: { owner:"activity", name:"최근 운동", attach:6, icon:"history", states:{normal:"첨부 기준 · 여러 종목", empty:"운동 기록 없음"}, direction:"날짜별로 묶고, 운동 이름과 종목별 성과를 같은 위치에서 읽을 수 있게 정렬했습니다.", notes:["운동 시간·열량과 달리기 페이스·심박", "근력 세트·무게·횟수, 실제 값이 있을 때만", "기록을 누르면 종목별 상세 예시"] },
  wellness: { owner:"wellness", name:"Wellness 측정 요약", attach:5, icon:"wellness", states:{normal:"첨부 기준 · 모두 측정", missing:"일부 지표 누락", empty:"측정 기록 없음"}, direction:"수면 예측과 측정 기록 아래에서 신체 나이 Beta로 이어집니다.", notes:["HRV·안정시 심박수·수면에서 각각 추세 상세로", "예측에 사용한 기록 접기·펼치기", "측정 기록 바로 아래 신체 나이 Beta 진입점"] },
  hrv: { owner:"wellness", name:"HRV 측정 상세", attach:4, icon:"wave", states:{normal:"첨부 기준 · 개인 범위 위", gap:"7일 중 측정 빠짐", stale:"오늘 측정 없음", forming:"개인 범위 계산 중", empty:"측정 기록 없음"}, direction:"금색 46 ms와 7일 선 그래프를 개인 범위 띠로 연결합니다.", notes:["19–44 ms 기준과 최신점의 위치 표시", "28일 중 27일 측정 · 선택 날짜별 예시값", "측정 출처 연결"] },
  rhr: { owner:"wellness", name:"안정시 심박수 측정 상세", attach:3, icon:"heart", states:{normal:"첨부 기준 · 개인 범위 안", gap:"7일 중 측정 빠짐", stale:"오늘 측정 없음", forming:"개인 범위 계산 중", empty:"측정 기록 없음"}, direction:"코럴색 61회/분이 개인 범위 하한에 있다는 점을 그래프에서 읽을 수 있습니다.", notes:["축에 표시 단위를 쓰고 측정값 변화가 읽히도록 범위 설정", "개인 범위 61–72회/분과 25/28일 표기", "측정 출처 연결"] },
  sleep: { owner:"wellness", name:"수면 측정 상세", attach:2, icon:"moon", states:{normal:"첨부 기준 · 개인 범위 안", gap:"7일 중 측정 빠짐", stale:"오늘 측정 없음", forming:"개인 범위 계산 중", empty:"측정 기록 없음"}, direction:"보라색 수면 시간과 하루 단위 막대로 각 날짜를 쉽게 훑습니다.", notes:["6시간 42분, 오늘 07:38 표시", "개인 범위 5시간 15분–7시간 20분", "23/28일 기록과 측정 출처 확인"] },
  setup: { owner:"life", name:"습관 비교 설정", attach:12, icon:"life", states:{normal:"첨부 기준 · 수면 선택", empty:"선택할 체크형 습관 없음", restricted:"수면 데이터 읽기 제한"}, direction:"습관을 먼저 고르고, 다음 날의 수면 또는 컨디션을 선택해 비교합니다.", notes:["선택한 지표의 아이콘·텍스트·체크 표시", "최근 60일과 그룹마다 5일 조건을 결과 버튼 가까이에 배치", "수면을 읽을 수 없으면 컨디션 비교 제공"] },
  compare: { owner:"life", name:"습관 비교 결과", attach:1, icon:"compare", states:{normal:"첨부 기준 · 18일 / 0일", ready:"두 그룹 표본 충족", tie:"두 그룹 평균이 같음", error:"기록 불러오기 실패"}, direction:"18일과 0일을 나란히 보여 주고, 비교에 필요한 기록을 5칸으로 표시합니다.", notes:["준비되면 표본 수, 두 평균, 평균 차이 표시", "두 집단 비교는 같은 0 기준 눈금 사용", "비교한 날짜와 측정값을 확인하는 경로 제공"] },
};
const owners = { today:"Today", activity:"Activity", wellness:"Wellness", life:"Life" };
const roots = { today:"today", activity:"menu", wellness:"wellness", life:"setup" };
const metrics = {
  hrv:{ name:"HRV", icon:"wave", unit:"ms", values:[29,34,27,43,39,41,46], axis:[20,40,60], domain:[10,60], range:[19,44], time:"11:27", coverage:27, position:"개인 범위 위" },
  rhr:{ name:"안정시 심박수", icon:"heart", unit:"회/분", values:[64,67,69,65,70,62,61], axis:[58,68,78], domain:[58,78], range:[61,72], time:"06:41", coverage:25, position:"개인 범위 안" },
  sleep:{ name:"수면", icon:"moon", unit:"시간", values:[365,411,385,370,306,421,402], axis:[0,240,480], domain:[0,480], range:[315,440], time:"07:38", coverage:23, position:"개인 범위 안" },
};
const params = new URLSearchParams(location.search);
const $ = (id) => document.getElementById(id);
const ordered = Object.keys(presets);
const model = {
  screen: ordered.includes(location.hash.slice(1)) ? location.hash.slice(1) : "today",
  state: "normal", history: [], metric:"sleep", habit:2, chartDay:6,
  calendarMode:"week", date: new Date(2026,11,7,12), calendarEdits:{}, trainingFilter:"all",
};
const habits = [
  { name:"물 한 잔", icon:"recycle", status:"완료" },
  { name:"스트레칭", icon:"trash", status:"완료" },
  { name:"저녁 독서", icon:"book", status:"완료" },
  { name:"산책", icon:"code", status:"1회" },
];
const dayLabels = ["월","화","수","목","금","토","일"];
const icon = (name, extra = "") => `<canvas class="ico ${extra}" data-icon="${name}" width="48" height="48" aria-hidden="true"></canvas>`;
const chevron = () => icon("next", "chevron");
const badgeIcon = (name) => `<span class="badge-icon">${icon(name)}</span>`;
const iconButton = (name, label, attr) => `<button class="icon-btn" type="button" aria-label="${label}" ${attr}>${icon(name)}</button>`;
const action = (label, attr, secondary = false) => `<button class="action${secondary ? " secondary" : ""}" type="button" ${attr}>${label}</button>`;
const go = (id) => `data-go="${id}"`;
const open = (id) => `data-open="${id}"`;
const row = (label, attr, { symbol, meta, value, detail, tone = "" } = {}) => `
  <button class="row ${tone}" type="button" ${attr}>${symbol ? badgeIcon(symbol) : ""}
    <span><strong>${label}</strong>${meta ? `<small class="meta">${meta}</small>` : ""}</span>
    ${value ? `<span class="trailing"><strong>${value}</strong>${detail ? `<small class="meta">${detail}</small>` : ""}</span>` : ""}
    ${chevron()}
  </button>`;
const chart = (name, style = "") => `<canvas class="chart ${style}" data-chart="${name}" aria-hidden="true"></canvas>`;
const mark = (type, text) => `<span class="${type}">${icon(type === "sage" ? "check" : type === "sleep" ? "moon" : "dot")} ${text}</span>`;
const empty = (heading, detail, symbol = "empty", button = "") => `<section class="panel empty">${badgeIcon(symbol)}<h2 class="section">${heading}</h2><p>${detail}</p>${button}</section>`;
const flow = (content, wide = false) => `<div class="app-flow${wide ? " with-panes" : ""}">${content}</div>`;
const title = (main, detail = "", back = !!model.history.length) => {
  const owner = presets[model.screen].owner;
  const aux = model.screen === "today" ? iconButton("calendar","날짜 선택",open("date")) :
    model.screen === "wellness" ? iconButton("chart","지표 상세",go("hrv")) : "";
  const isDetail = !["today","wellness","menu","setup"].includes(model.screen);
  const previous = owner === "today" ? "today" : owner === "activity" ? "menu" : owner === "wellness" ? "wellness" : "setup";
  return `<div class="art" aria-hidden="true"></div>
    <div class="topline">${back || isDetail ? iconButton("back","뒤로",back ? "data-back" : go(previous)) : ""}
      <span>${["today","wellness"].includes(model.screen) ? "" : owners[owner]}</span><div class="top-actions">${aux}</div></div>
    <header class="heading"><h1>${main}</h1>${detail ? `<p>${detail}</p>` : ""}</header>`;
};
const duration = (minutes) => minutes >= 60 ? `${Math.floor(minutes / 60)}시간 ${minutes % 60}분` : `${minutes}분`;
function measure(metric, value, stylized = false) {
  const part = (number, unit, inner = false) => stylized ? `${number}<span class="unit${inner ? " inner" : ""}">${unit}</span>` : `${number}${unit === "ms" ? " " : ""}${unit}`;
  if (metric === "sleep") return stylized ? part(Math.floor(value/60),"시간",true) + part(value % 60,"분") : duration(value);
  return part(value, metrics[metric].unit);
}
function marks(count, total, style) {
  return `<div class="${style}" aria-hidden="true">${Array.from({length:total}, (_, i) => `<i class="${i < count ? "on" : ""}"></i>`).join("")}</div>`;
}
const bar = (pct) => `<div class="compare-bar" aria-hidden="true"><i style="width:${pct}%"></i></div>`;
const metricTitle = (id) => `<span class="metric-title">${icon(metrics[id].icon)}${metrics[id].name}</span>`;
const latest = (id) => metrics[id].values.at(-1);
const metricSymbol = (symbol, extra = "") => `<span class="metric-symbol ${extra}">${icon(symbol)}</span>`;

function today() {
  const missing = model.state === "missing";
  const planned = model.state === "planned";
  return title("Today", "12월 6일 일요일") + flow(`
    <section class="hero score-hero span">
      <div class="cond-head"><div class="score-ring" aria-label="컨디션 67점"><span>67</span></div>
      <div><h2>오늘의 컨디션</h2><p class="meta">개인 기록 기준</p></div></div>
      ${chart("condition","cond")}
    </section>
    <section class="panel today-brief pane">
      <h2 class="section">하루 브리핑</h2>
      <div class="lead">${missing ? "오늘 수면 기록이 없어요" : "최근 평균보다 <b>12분</b> 길게 잤어요"}</div>
      <div class="split">
        <div class="stat sleep">${metricTitle("sleep")}<span class="value">${missing ? "—" : measure("sleep",402,true)}</span></div>
        <div class="stat rhr">${metricTitle("rhr")}<span class="value">${measure("rhr",61,true)}</span></div>
      </div>
      ${row("측정 근거",go("evidence"),{symbol:"wave"})}
      ${row(planned ? "지구력 러닝 · 40분" : "계획한 운동 없음",go("menu"),{symbol:"activity",meta:"오늘 계획"})}
    </section>
    <section class="panel pane">
      <h2 class="section">하루 기록</h2>
      ${missing ? '<p class="meta">시각이 있는 기록이 없어요.</p>' : `<div class="timeline-item"><div class="row"><span class="time">07:38</span><span><strong>수면 종료</strong><small class="meta">6시간 42분</small></span></div></div>`}
      ${row("하루 타임라인 보기",go("timeline"),{symbol:"history"})}
    </section>
    <section class="panel sleep span">${row("회복 & 수면",go("sleep"),{symbol:"moon",value:missing ? "—" : "6시간 42분", detail:"지난 수면"})}</section>`, true);
}
function evidence() {
  const normal = model.state === "normal";
  const sleepCard = `<section class="hero sleep pane"><div class="hero-head"><div>
    <h2>지난 수면</h2>
    <div class="value hero-value">${measure("sleep",402,true)}</div>
    <p class="meta">12월 6일 07:38</p>
  </div>${metricSymbol("moon")}</div>
  <div class="evidence-bars" aria-label="당일 6시간 42분, 이전 14일 평균 6시간 30분">
    <span>12월 6일</span>${bar(402/4.8)}<strong>6시간 42분</strong>
    <span>14일 평균</span>${bar(390/4.8)}<strong>6시간 30분</strong>
  </div>
  <hr class="rule"><div class="foot"><span>이전 14일 중 10일 측정</span><strong class="focus">평균보다 12분 길게</strong></div>
  ${row("수면 측정 출처",open("source-sleep"),{symbol:"device",tone:"sleep"})}</section>`;
  return title("측정 근거","2026년 12월 6일 일요일") + flow(model.state === "empty" ?
    empty("이날의 측정 기록이 없어요","Apple 건강에 기록이 들어오면 여기에서 확인할 수 있어요.","wave") : `
    ${sleepCard}
    <section class="panel pane"><h2 class="section">함께 본 측정값</h2>
      ${row("HRV",open("source-hrv"),{symbol:"wave",meta:"11:27",value:normal ? "46 ms" : "측정 없음",tone:"hrv"})}
      ${row("안정시 심박수",open("source-rhr"),{symbol:"heart",meta:"06:41 · 개인 범위 61–72회/분",value:"61회/분",tone:"rhr"})}
    </section>
    <section class="panel span">${row("오늘 계획",go("menu"),{symbol:"calendar",meta:"계획한 운동 없음"})}</section>`, true);
}
function timeline() {
  if(model.state === "empty") return title("하루 타임라인","12월 6일 일요일") + flow(empty("이날의 기록이 없어요","수면·운동·습관 기록을 여기에서 한 번에 볼 수 있어요.","history"));
  const item = (time,name,value,attr) => `<div class="timeline-item"><button class="row" ${attr}><span class="time">${time}</span><span><strong>${name}</strong><small class="meta">${value}</small></span>${chevron()}</button></div>`;
  return title("하루 타임라인","2026년 12월 6일 일요일") + flow(`
    <section class="hero sleep pane">
      <h2>시간순 기록</h2>
      ${item("07:38","수면 종료","6시간 42분",go("sleep"))}
      ${model.state === "more" ? item("12:45","걷기","10분",open("workout-walk")) + item("18:20","전신 근력 운동","30분",open("routine")) : ""}
    </section>
    <section class="panel pane"><h2 class="section">하루 합계</h2><p class="meta">시각을 기록하지 않은 습관 ${habits.length}개</p>
      ${habits.map((habit,i) => row(habit.name,open(`habit-${i}`),{symbol:habit.icon,value:habit.status,tone:"habit"})).join("")}
    </section>`, true);
}
function wellness() {
  const mode = model.state;
  const tile = (id, unavailable = false) => `<button type="button" class="metric-tile ${id}" ${go(id)}>
    ${metricTitle(id)}<span class="value">${unavailable ? "—" : measure(id,latest(id),true)}</span>
    ${unavailable ? "" : chart(id,"micro")}<span class="meta">${unavailable ? "측정 없음" : metrics[id].position}</span></button>`;
  return title("Wellness") + flow(`
    ${mode === "empty" ? empty("수면 예측을 준비 중이에요","수면과 활동 기록이 쌓이면 오늘 밤의 수면 조건을 볼 수 있어요.","moon") : `
      <section class="hero sleep span"><div class="hero-head"><div>
        <h2>오늘 밤 수면</h2><div class="value hero-value" >72<span class="unit">점</span></div>
        <p class="meta">좋음 · 보통 신뢰도</p></div>${metricSymbol("moon")}</div>
        <div class="pred-meter" aria-label="수면 예측 72점, 0에서 100점"><i style="width:72%"></i></div>
        <div class="meter-scale"><span>0</span><span>100</span></div>
        <details class="disclosure"><summary>예측에 사용한 기록</summary><p>최근 수면과 활동 기록을 참고했어요.</p><p class="meta">지난 수면 · 6시간 42분</p></details>
      </section>`}
    <section class="panel span"><h2 class="section">측정 기록</h2>
      <div class="metrics">${tile("hrv",mode !== "normal")}${tile("rhr",mode === "empty")}${tile("sleep",mode === "empty")}</div>
    </section>
    <a class="panel link span body-age-entry" href="dune-body-age-beta.html#${mode === "empty" ? "age-sparse" : "age-ready"}">
      <div class="body-age-content">
        <strong class="body-age-title">신체 나이 <span class="body-age-beta" lang="en">Beta</span></strong>
        <div class="body-age-values">
          ${mode === "empty" ? '<span class="body-age-pending">기록을 더 모으는 중</span>' : '<span class="body-age-estimate" aria-label="추정 신체 나이 38세">38<span>세</span></span>'}
          <span class="body-age-reference"><span>만 나이</span><strong>40세</strong></span>
        </div>
      </div>
      ${chevron()}
    </a>
    <section class="panel span"><h2 class="section">다른 건강 지표</h2>
      <div class="split"><div class="stat rhr">${icon("heart")} 심박수<span class="value">${mode === "empty" ? "—" : "72"}<span class="unit">회/분</span></span></div>
      <div class="stat sage">${icon("wave")} 혈중 산소<span class="value">${mode === "empty" ? "—" : "97"}<span class="unit">%</span></span></div></div>
    </section>`,true);
}
function metricValues(id) {
  const values = metrics[id].values.slice();
  if (model.state === "gap") values[3] = null;
  if (model.state === "stale") values[6] = null;
  if (model.state === "forming") values.splice(0,5,null,null,null,null,null);
  return values;
}
function vital(id) {
  const item = metrics[id];
  const state = model.state;
  if (state === "empty") return title(item.name) + flow(empty("아직 측정 기록이 없어요","Apple 건강에 기록이 들어오면 최근 추세와 출처를 볼 수 있어요.",item.icon));
  const stale = state === "stale";
  const forming = state === "forming";
  const values = metricValues(id);
  const range = id === "sleep" ? "5시간 15분–7시간 20분" : `${item.range.join("–")}${id === "hrv" ? " " : ""}${item.unit}`;
  const measured = forming ? 2 : item.coverage - (stale || state === "gap" ? 1 : 0);
  return title(item.name) + flow(`
    <section class="hero ${id} span"><div class="hero-head">
    <div><span class="caption">마지막 측정</span><div class="value hero-value">${measure(id,stale ? values[5] : latest(id),true)}</div>
      <p class="meta">${stale ? "12월 5일" : "12월 6일"} ${item.time}</p>
      ${forming ? "" : `<span class="pill">${icon(stale ? "clock" : id === "hrv" ? "chart" : "check")}${stale ? "오늘 측정 없음" : item.position}</span>`}
    </div>${metricSymbol(item.icon)}</div></section>
    <section class="panel ${id} pane">
      <h2 class="section">최근 7일</h2><div class="range-key"><span>11월 30일–12월 6일</span><span>${item.unit}</span></div>
      ${chart(id)}<div class="chart-days" aria-label="측정일 선택">${dayLabels.map((label,i) => `<button type="button" data-chart-day="${i}" aria-label="${label}요일, ${values[i] === null ? "측정 없음" : measure(id,values[i])}" aria-pressed="${model.chartDay === i}">${label}</button>`).join("")}</div>
      <div class="range-key"><span class="chart-label" aria-live="polite">${dayLabels[model.chartDay]}요일 · ${values[model.chartDay] === null ? "측정 없음" : measure(id,values[model.chartDay])}</span>${forming ? "" : "<span><i></i>개인 범위</span>"}</div>
    </section>
    <section class="panel ${id} pane"><h2 class="section">개인 범위</h2>
      <div class="value" style="font-size:1.36em">${forming ? "기록을 모으는 중이에요" : range}</div>
      <p class="meta" style="margin-top:6px">${forming ? "최근 28일에 7일 이상 측정하면 범위를 볼 수 있어요." : "최근 28일에 측정한 값의 중앙 80%"}</p>
      ${marks(measured,28,"range-rail")}<div class="foot"><span>28일 중 ${measured}일 측정</span></div>
      ${row("측정 출처",open(`source-${id}`),{symbol:"device",tone:id})}
    </section>`,true);
}

function menu() {
  const state = model.state;
  const labels = {normal:"오늘 계획이 비어 있어요", planned:"지구력 러닝이 예정돼 있어요", rest:"오늘은 계획한 휴식일이에요"};
  return title("운동 메뉴","12월 6일 일요일") + flow(`
    <section class="hero plan-hero pane train">
      <span class="motif">${metricSymbol(state === "rest" ? "moon" : "run")}</span>
      <span class="caption">12월 6일</span><h2>오늘 계획</h2><p>${labels[state]}</p>
      ${action("오늘 계획 보기",open("today-plan"))}
    </section>
    <section class="panel route-list pane">
      ${row("주간 운동 계획",go("calendar"),{symbol:"calendar",meta:"날짜별 계획과 기록"})}
      ${row("시간으로 찾기",open("time"),{symbol:"clock",meta:"가능한 시간에 맞는 운동"})}
      ${row("최근 운동",go("workouts"),{symbol:"history",meta:"운동 기록과 세부 성과"})}
    </section>`,true);
}
const workoutsByDate = [
  {date:"12월 4일", rows:[["stairs","천국의 계단","36분","321 kcal"]]},
  {date:"12월 3일", rows:[["run","달리기","35분","368 kcal","6′50″/km · 138회/분 · 5K"],["lift","시티드 케이블 로우","9분","35 kcal","4세트 · 30–37kg · 44회"],["lift","랫 풀다운","10분","38 kcal","4세트 · 30–40kg · 40회"]]},
  {date:"12월 2일", rows:[["stairs","천국의 계단","28분","246 kcal"]]},
  {date:"12월 1일", rows:[["run","달리기","34분","349 kcal","6′42″/km · 134회/분 · 5K"],["lift","체스트 프레스 머신","25분","101 kcal","8세트 · 45–60kg · 72회"]]},
  {date:"11월 30일",rows:[["run","걷기","18분","70 kcal","16′40″/km · 103회/분"],["stairs","천국의 계단","32분","235 kcal"]]},
  {date:"11월 28일",rows:[["run","달리기","52분","480 kcal"],["run","달리기","1분",""]]},
  {date:"11월 27일",rows:[["stairs","천국의 계단","29분","236 kcal"],["lift","시티드 케이블 로우","9분","33 kcal","4세트 · 30–37kg · 43회"]]},
];
function workouts() {
  return title("최근 운동","2026년 11월–12월") + flow(model.state === "empty" ?
    empty("아직 운동 기록이 없어요","저장한 운동이 날짜별로 표시돼요.","history") : workoutsByDate.map((group,g) => `
    <section class="day-group pane"><h2>${group.date}<span>${group.rows.length}건</span></h2>
      <div class="panel">${group.rows.map(([symbol,name,time,energy,extra],i) => `
        <button class="row ${symbol === "lift" ? "rhr" : "train"}" type="button" ${open(`workout-${g}-${i}`)}>
        ${badgeIcon(symbol)}<span class="workout-name"><strong>${name}</strong><small class="meta">${time}${extra ? " · " + extra : ""}</small></span>
        ${energy ? `<span class="workout-value">${energy.split(" ")[0]}<small>kcal</small></span>` : ""}${chevron()}</button>`).join("")}</div>
    </section>`).join(""),true);
}

const weekdays = ["일","월","화","수","목","금","토"];
const routines = [
  ["지구력 러닝",60,"run"],["하체 근력 운동",45,"lift"],["지구력 러닝",40,"run"],
  ["전신 근력 운동",30,"lift"],["계단 인터벌",25,"stairs"],["계단 인터벌",20,"stairs"],["가벼운 러닝",15,"run"],
];
function shifted(date, amount) {
  return new Date(date.getFullYear(),date.getMonth(),date.getDate()+amount,12);
}
function dateKey(date) {
  return [date.getFullYear(),date.getMonth()+1,date.getDate()].join("-");
}
function dateLabel(date) {
  return `${date.getMonth()+1}월 ${date.getDate()}일`;
}
const calendarSamples = {
  "2026-12-3":{ records:["달리기","시티드 케이블 로우","랫 풀다운"] },
  "2026-12-4":{ records:["천국의 계단"] },
  "2026-12-9":{ plan:routines[2] }, "2026-12-10":{ rest:true }, "2026-12-11":{ plan:routines[3] },
};
function calendarData(date) {
  const key = dateKey(date);
  return { ...calendarSamples[key], ...model.calendarEdits[key] };
}
function calendar() {
  const weekly = model.calendarMode === "week";
  const selected = model.date;
  const first = shifted(selected,-selected.getDay());
  const last = shifted(first,6);
  const monthFirst = new Date(selected.getFullYear(),selected.getMonth(),1,12);
  const monthStart = shifted(monthFirst,-monthFirst.getDay());
  const days = Array.from({length:weekly ? 7 : 7*Math.ceil((monthFirst.getDay()+new Date(selected.getFullYear(),selected.getMonth()+1,0).getDate())/7)},(_,i) => shifted(weekly ? first : monthStart,i));
  const item = calendarData(selected);
  const showing = item.records?.filter(name => model.trainingFilter === "all" || name === model.trainingFilter);
  const period = weekly ? `${dateLabel(first)}–${last.getMonth() === first.getMonth() ? last.getDate()+"일" : dateLabel(last)}` : `${selected.getFullYear()}년 ${selected.getMonth()+1}월`;
  const dateOptions = days.map(date => {
    if (!weekly && date.getMonth() !== selected.getMonth()) return "<span></span>";
    const state = calendarData(date);
    const labels = [state.plan && "예정",state.records?.length && "기록",state.rest && "휴식"].filter(Boolean);
    return `<button type="button" aria-label="${dateLabel(date)}${labels.length ? ", "+labels.join(", ") : ""}" data-date="${dateKey(date)}" aria-pressed="${dateKey(date) === dateKey(selected)}">${date.getDate()}
      <span class="cal-marks">${state.plan ? icon("dot") : ""}${state.records?.length ? `<span class="sage">${icon("check")}</span>` : ""}${state.rest ? `<span class="sleep">${icon("moon")}</span>` : ""}</span></button>`;
  }).join("");
  return title("훈련 캘린더") + flow(`
    <section class="hero pane"><div class="cal-top">
      ${iconButton("back","이전 기간",'data-period="-1"')}<h2 class="section">${period}</h2>${iconButton("next","다음 기간",'data-period="1"')}</div>
      <div class="switcher"><button data-calendar="week" aria-pressed="${weekly}">주간</button><button data-calendar="month" aria-pressed="${!weekly}">월간</button></div>
      <div class="calendar">${weekdays.map(label => `<span class="weekday">${label}</span>`).join("")}${dateOptions}</div>
      <div class="legend">${mark("train","예정")}${mark("sage","기록")}${mark("sleep","휴식")}</div>
    </section>
    <section class="panel pane"><h2 class="section">${dateLabel(selected)} ${weekdays[selected.getDay()]}요일</h2>
      ${item.plan ? row(item.plan[0],open("routine"),{symbol:item.plan[2],meta:duration(item.plan[1]),value:"예정",tone:"train"}) :
        `<p class="day-note">${item.rest ? "계획한 휴식일이에요." : "계획한 운동이 없어요."}</p>`}
      <div class="switcher"><button data-rest>${item.rest ? "휴식일 해제" : "휴식일로 지정"}</button></div>
      ${action("운동 추가",open("add"),!item.rest && !!item.plan)}
      <hr class="rule"><h2 class="section">운동 기록</h2>
      ${row("종목",open("filter"),{symbol:"filter",value:model.trainingFilter === "all" ? "전체" : model.trainingFilter})}
      ${showing?.length ? showing.map(name => row(name,open("record"),{symbol:"check",value:"완료",tone:"sage"})).join("") :
        `<p class="meta">${item.records?.length ? "선택한 종목의 기록이 없어요." : "이날 기록한 운동이 없어요."}</p>`}
    </section>`,true);
}
function setup() {
  const state = model.state;
  const disabled = state === "restricted";
  const choices = [
    ["sleep","다음 날 수면","moon"],
    ["condition","다음 날 컨디션","wave"],
  ].map(([type,label,symbol]) => `<button type="button" class="${type === "sleep" ? "sleep" : "train"}" data-metric="${type}" aria-pressed="${model.metric === type}" ${disabled && type === "sleep" ? " disabled" : ""}>
      <div class="opt-icon">${icon(symbol)}${model.metric === type ? icon("check") : ""}</div>${label}</button>`).join("");
  return title("습관 비교","습관을 한 날과 안 한 날의 다음 날 기록",!!model.history.length) + flow(state === "empty" ?
    empty("비교할 습관이 없어요","완료 여부를 남길 수 있는 체크형 습관을 기록하면 비교할 수 있어요.","life") : `
    <section class="hero span"><div class="hero-head"><div><span class="caption">습관</span>
      <h2 style="font-size:1.44em;margin-bottom:4px">${habits[model.habit].name}</h2>
      ${row("습관 선택",open("habits"),{tone:"habit"})}</div>${metricSymbol(habits[model.habit].icon)}</div>
    </section>
    <section class="panel pane"><h2 class="section">비교 지표</h2>
      <div class="metric-options">${choices}</div>
      ${disabled ? '<p class="meta" style="margin-top:8px">수면 기록을 읽을 수 없어 컨디션만 비교할 수 있어요.</p>' : ""}
    </section>
    <section class="panel pane"><h2 class="section">최근 60일</h2><p class="meta">두 그룹에 다음 날 측정 기록이 각각 5일 이상 필요해요.</p>
      <div style="margin-top:12px">${action("비교 결과 보기",go("compare"))}</div>
    </section>`,true);
}
function compare() {
  const sleep = model.metric === "sleep";
  const tone = sleep ? "sleep" : "train";
  const state = model.state;
  const ready = state === "ready" || state === "tie";
  const tie = state === "tie";
  const done = sleep ? 414 : 76;
  const notDone = tie ? done : sleep ? 391 : 71;
  const difference = done-notDone;
  const name = sleep ? "다음 날 수면" : "다음 날 컨디션";
  const format = value => sleep ? duration(value) : `${value}점`;
  const group = (label,count) => `<div class="stat">
    <div class="group-label">${label}</div><div class="value group-count">${count}<span class="unit-text">일</span></div>
    ${marks(Math.min(count,5),5,"threshold")}<div class="meta">${count >= 5 ? "기준 충족" : `${5-count}일 더 필요`}</div></div>`;
  return title(name,habits[model.habit].name) + flow(state === "error" ?
    empty("측정 기록을 불러올 수 없어요","잠시 후 다시 시도해 주세요.","compare",action("다시 시도",'data-apply-state="normal"')) : ready ?
    `<section class="hero compare-card ${tone} span"><div class="hero-head">
      <div><h2>${tie ? "두 그룹 평균이 같아요" : "습관을 한 날 다음 날"}</h2>
      <div class="value hero-value">${tie ? format(done) : "+" + difference + (sleep ? '<span class="unit">분</span>' : '<span class="unit">점</span>')}</div>
      <p class="meta">최근 60일에 함께 관측한 기록</p></div>${metricSymbol("compare")}</div>
    </section>
    <section class="panel ${tone} pane"><h2 class="section">두 그룹의 평균</h2>
      <div class="stat"><div class="foot"><span>습관을 한 날 · 18일</span><strong>${format(done)}</strong></div>${bar(done/(sleep ? 480 : 100)*100)}</div>
      <div class="stat"><div class="foot"><span>습관을 안 한 날 · 8일</span><strong>${format(notDone)}</strong></div>${bar(notDone/(sleep ? 480 : 100)*100)}</div>
      <div class="foot"><span>${sleep ? "0시간" : "0점"}</span><span>${sleep ? "8시간" : "100점"}</span></div>
    </section>
    <section class="panel pane">${row("비교한 날짜 보기",open("pairs"),{symbol:"calendar"})}</section>` :
    `<section class="hero compare-card ${tone} span"><div class="hero-head"><div>
      <span class="caption">최근 60일</span><h2>비교할 기록을 모으고 있어요</h2><p class="meta">그룹별로 측정 기록이 5일 이상 필요해요.</p>
    </div>${metricSymbol("compare")}</div></section>
    <section class="panel ${tone} span"><h2 class="section">비교할 수 있는 날</h2>
      <div class="split">${group("습관을 한 날",18)}${group("습관을 안 한 날",0)}</div>
      <p class="meta" style="margin-top:9px">습관 여부와 다음 날 측정값이 모두 있는 날을 세어요.</p>
    </section>
    <section class="panel span">${row("비교 설정",go("setup"),{symbol:"filter"})}</section>`,true);
}

const renderers = {today,evidence,timeline,menu,calendar,workouts,wellness,setup,compare,
  hrv:()=>vital("hrv"),rhr:()=>vital("rhr"),sleep:()=>vital("sleep")};
const viewport = $("app-scroll");
const device = $("device");
const dialog = $("preview-dialog");

function paint() {
  for (const el of document.querySelectorAll("canvas[data-icon]")) {
    const ctx = el.getContext("2d");
    ctx.setTransform(2,0,0,2,0,0);
    ctx.clearRect(0,0,24,24);
    ctx.strokeStyle = getComputedStyle(el).color;
    ctx.lineWidth = 1.7;
    ctx.lineCap = "round";
    ctx.lineJoin = "round";
    ctx.stroke(new Path2D(iconPaths[el.dataset.icon]));
  }
  for (const el of document.querySelectorAll("canvas[data-chart]")) paintChart(el);
}
function paintChart(el) {
  const metric = el.dataset.chart;
  const data = metrics[metric];
  const contextOnly = !data || el.classList.contains("micro");
  const values = data ? (model.screen === metric ? metricValues(metric) : data.values) : [71,64,56,61,62,58,57,61,65,67];
  const domain = data ? data.domain : [50,74];
  const [min,max] = domain;
  const styles = getComputedStyle(device);
  const color = styles.getPropertyValue(data ? "--"+metric : "--train").trim();
  const [w,h] = [el.clientWidth,el.clientHeight];
  if (!w || !h) return;
  const resolution = Math.min(window.devicePixelRatio || 1,2);
  el.width = w * resolution;
  el.height = h * resolution;
  const ctx = el.getContext("2d");
  ctx.scale(resolution,resolution);
  const left = contextOnly ? 3 : 4;
  const right = w-(contextOnly ? 3 : 28);
  const step = (right-left)/(contextOnly ? values.length-1 : values.length);
  const x = i => left + step*(i+(contextOnly ? 0 : .5));
  const y = value => (h-8) - (h-17)*(value-min)/(max-min);
  if (!contextOnly) {
    if (model.state !== "forming") {
      ctx.fillStyle = color+"22";
      ctx.fillRect(left,y(data.range[1]),right-left,y(data.range[0])-y(data.range[1]));
      ctx.setLineDash([3,4]);
      ctx.strokeStyle = color+"80";
      for (const bound of data.range) {
        ctx.beginPath(); ctx.moveTo(left,y(bound)); ctx.lineTo(right,y(bound)); ctx.stroke();
      }
      ctx.setLineDash([]);
    }
    for (const tick of data.axis) {
      ctx.strokeStyle = styles.getPropertyValue("--edge").trim();
      ctx.beginPath(); ctx.moveTo(left,y(tick)); ctx.lineTo(right,y(tick)); ctx.stroke();
      ctx.fillStyle = styles.getPropertyValue("--muted").trim();
      ctx.font = "10px -apple-system";
      ctx.fillText(metric === "sleep" ? tick/60 : tick,right+5,y(tick)+3);
    }
    ctx.strokeStyle = color+"70";
    ctx.beginPath(); ctx.moveTo(x(model.chartDay),5); ctx.lineTo(x(model.chartDay),h-5); ctx.stroke();
  }
  if (metric === "sleep" && !contextOnly) {
    const width = Math.min(25,step*.64);
    values.forEach((value,i) => {
      if (value === null) return;
      const fill = ctx.createLinearGradient(0,y(value),0,y(0));
      fill.addColorStop(0,color + (i === model.chartDay ? "ff" : "c0"));
      fill.addColorStop(1,color+"3d");
      ctx.fillStyle = fill;
      ctx.beginPath(); ctx.roundRect(x(i)-width/2,y(value),width,y(0)-y(value),5); ctx.fill();
    });
    return;
  }
  ctx.strokeStyle = color;
  ctx.lineWidth = contextOnly ? 1.65 : 2.25;
  ctx.lineJoin = "round";
  ctx.beginPath();
  values.forEach((value,i) => {
    if (value === null) return;
    if (i === 0 || values[i-1] === null) ctx.moveTo(x(i),y(value));
    else ctx.lineTo(x(i),y(value));
  });
  ctx.stroke();
  values.forEach((value,i) => {
    if (value === null || (contextOnly && i !== values.length-1)) return;
    const current = i === model.chartDay && !contextOnly;
    ctx.beginPath(); ctx.arc(x(i),y(value),current ? 5 : 2.6,0,2*Math.PI);
    ctx.fillStyle = current ? styles.getPropertyValue("--deep").trim() : color;
    ctx.fill();
    if (current) ctx.stroke();
  });
}
function updateSettings() {
  device.dataset.mode = $("mode").value;
  device.dataset.theme = $("theme").value;
  device.dataset.emphasis = $("emphasis").value;
  device.dataset.scale = $("profile").value;
  $("stage").dataset.profile = $("profile").value;
  paint();
}
function render(reset = false) {
  const current = presets[model.screen];
  device.dataset.owner = current.owner;
  const offset = viewport.scrollTop;
  $("content").innerHTML = renderers[model.screen]();
  $("tabs").innerHTML = Object.entries(owners).map(([id,label]) =>
    `<button type="button" data-tab="${id}" ${id === current.owner ? 'aria-current="page"' : ""}>${icon(id)}${label}</button>`).join("");
  $("screen-menu").innerHTML = Object.entries(owners).map(([owner,label]) => `<h2>${label}</h2>${ordered.filter(id=>presets[id].owner===owner).map(id =>
    `<button type="button" data-pick="${id}" ${id === model.screen ? 'aria-current="page"' : ""}>${icon(presets[id].icon)}${presets[id].name}</button>`).join("")}`).join("");
  $("owner-label").textContent = owners[current.owner];
  $("attachment").textContent = "첨부 " + current.attach;
  $("screen-name").textContent = current.name;
  $("screen-direction").textContent = current.direction;
  $("screen-notes").innerHTML = current.notes.map(note => `<li>${note}</li>`).join("");
  $("state").innerHTML = Object.entries(current.states).map(([name,label]) => `<option value="${name}">${label}</option>`).join("");
  $("state").value = model.state;
  history.replaceState(null,"","#"+model.screen);
  viewport.scrollTop = reset ? 0 : offset;
  paint();
}
function selectState(state) {
  model.state = state;
  if (model.screen === "setup" && state === "restricted") model.metric = "condition";
  if (model.screen === "calendar") {
    const selectedDay = {normal:7,planned:9,rest:10,recorded:4}[state];
    model.date = new Date(2026,11,selectedDay,12);
    model.calendarEdits = {};
    model.trainingFilter = "all";
  }
  if (metrics[model.screen]) model.chartDay = state === "stale" ? 5 : 6;
  render(true);
}
function selectScreen(id, push = false) {
  if (!presets[id]) return;
  if (push) model.history.push({screen:model.screen,state:model.state,scroll:viewport.scrollTop,chartDay:model.chartDay});
  else model.history = [];
  model.screen = id;
  model.state = "normal";
  model.chartDay = 6;
  showGallery(false);
  render(true);
}
function back() {
  const previous = model.history.pop();
  if (!previous) return;
  model.screen = previous.screen;
  model.state = previous.state;
  model.chartDay = previous.chartDay;
  render(true);
  viewport.scrollTop = previous.scroll;
}
function showGallery(show) {
  document.body.dataset.gallery = String(show);
  $("gallery").hidden = !show;
  document.querySelector("button[data-gallery]").textContent = show ? "화면별 조작 시안" : "12장 한눈에";
}
function modal(heading,body) {
  dialog.innerHTML = `<div class="dialog-head"><h2 id="dialog-title">${heading}</h2>${iconButton("close","닫기","data-close")}</div>${body}`;
  dialog.setAttribute("aria-labelledby","dialog-title");
  if (!dialog.open) dialog.showModal();
  paint();
}
function workoutDialog(key) {
  const [,group,index] = key.split("-");
  const workout = workoutsByDate[group]?.rows[index] || workoutsByDate[4].rows[0];
  const [symbol,name,time,energy,extra] = workout;
  modal(name,`<section class="panel train">${badgeIcon(symbol)}<p>${workoutsByDate[group]?.date || "12월 6일"}</p><h2>${time}</h2>${energy ? `<p>${energy}</p>` : ""}${extra ? `<p>${extra}</p>` : ""}<p class="meta">Apple 건강 기록 예시</p></section>`);
}
function openDialog(id) {
  if (id.startsWith("source-")) {
    const metric = id.slice(7);
    const item = metrics[metric];
    if (!item) return;
    const missing = model.screen === "evidence" && model.state === "missing" && metric === "hrv";
    if (missing) {
      modal("HRV 측정 출처",empty("표시할 측정 기록이 없어요","이날 Apple 건강에서 가져온 HRV 기록이 없어요.","wave"));
      return;
    }
    const stale = model.screen === metric && model.state === "stale";
    modal(item.name+" 측정 출처",`<section class="panel ${metric}"><span class="metric-title">${icon("device")} Apple 건강</span><h2 class="value">${measure(metric,stale ? item.values[5] : latest(metric))}</h2><p>${stale ? "12월 5일" : "12월 6일"} ${item.time}</p><p class="meta">표시값에 사용한 기록</p></section>`);
    return;
  }
  if (id.startsWith("workout-")) {
    workoutDialog(id);
    return;
  }
  if (id.startsWith("habit-")) {
    const habit = habits[Number(id.slice(6))];
    modal(habit.name,`<p>12월 6일 · ${habit.status}</p>`);
    return;
  }
  const display = {
    habits: () => modal("습관 선택",habits.slice(0,3).map((habit,i)=>row(habit.name,`data-habit="${i}"`,{symbol:habit.icon,value:model.habit===i ? "선택됨" : ""})).join("")),
    add: () => modal("운동 추가",routines.map(([name,minutes,symbol],i)=>row(name,`data-add="${i}"`,{symbol,value:duration(minutes)})).join("")),
    filter: () => modal("운동 종목",["all","달리기","천국의 계단","시티드 케이블 로우","랫 풀다운"].map(name=>row(name==="all" ? "전체" : name,`data-filter="${name}"`,{value:model.trainingFilter===name ? "선택됨" : ""})).join("")),
    "today-plan": () => modal("오늘 계획",`<p>${model.state === "rest" ? "오늘은 계획한 휴식일이에요." : model.state === "planned" ? "지구력 러닝 · 40분" : "계획한 운동이 없어요."}</p>${action("훈련 캘린더 보기",go("calendar"))}`),
    time: () => modal("시간으로 찾기",'<form id="time-form"><label>가능한 시간(분)<input type="number" min="1" max="240" value="27" required></label>'+action("운동 찾기",'data-find')+'</form><div id="time-results" aria-live="polite"></div>'),
    date: () => modal("날짜",'<p>2026년 12월 6일 일요일</p>'),
    routine: () => {
      const plan = model.screen === "calendar" ? calendarData(model.date).plan : routines[3];
      modal(plan?.[0] || "예정 운동",`<p>${plan ? duration(plan[1]) : "계획한 운동이 없어요."}</p>`);
    },
    record: () => modal("저장된 운동",`<p>${dateLabel(model.date)} · 활동에 기록된 운동</p>`),
    pairs: () => modal("비교한 날짜",`<p>최근 60일 중 비교에 사용한 날짜 예시</p>
      <div class="panel"><div class="row"><span><strong>12월 3일 · 습관을 한 날</strong><small class="meta">12월 4일 측정</small></span><strong class="trailing">${model.metric === "sleep" ? "7시간 10분" : "76점"}</strong></div>
      <div class="row"><span><strong>12월 1일 · 습관을 안 한 날</strong><small class="meta">12월 2일 측정</small></span><strong class="trailing">${model.metric === "sleep" ? "6시간 20분" : "71점"}</strong></div></div>`),
  };
  display[id]?.();
}
function findByTime() {
  const form = $("time-form");
  if (!form.reportValidity()) return;
  const minutes = Number(form.elements[0].value);
  const eligible = routines.filter(item=>item[1]<=minutes);
  $("time-results").innerHTML = eligible.length ? eligible.map(([name,time,symbol]) => `<div class="row">${badgeIcon(symbol)}<strong>${name}</strong><span class="trailing">${duration(time)}</span></div>`).join("") : "<p>이 시간에 맞는 운동이 없어요.</p>";
  paint();
}
function updateCalendarDate(data) {
  if (data.date) {
    const [year,month,date] = data.date.split("-").map(Number);
    model.date = new Date(year,month-1,date,12);
  } else if (data.period) {
    const step = Number(data.period);
    model.date = model.calendarMode === "week" ? shifted(model.date,step*7) :
      new Date(model.date.getFullYear(),model.date.getMonth()+step,1,12);
  } else {
    model.calendarMode = data.calendar;
  }
  render();
}
document.addEventListener("click",event=>{
  const button = event.target.closest("button");
  if (!button) return;
  const data = button.dataset;
  if (data.pick) selectScreen(data.pick);
  else if (data.go) {
    if (dialog.open) dialog.close();
    selectScreen(data.go,true);
  } else if (data.tab) selectScreen(roots[data.tab]);
  else if ("back" in data) back();
  else if ("gallery" in data) showGallery($("gallery").hidden);
  else if (data.open) openDialog(data.open);
  else if ("close" in data) dialog.close();
  else if ("find" in data) findByTime();
  else if (data.applyState) selectState(data.applyState);
  else if (data.metric) {
    model.metric = data.metric;
    render();
    document.querySelector(`[data-metric="${data.metric}"]`)?.focus({preventScroll:true});
  } else if (data.habit) {
    model.habit = Number(data.habit);
    dialog.close();
    render();
    document.querySelector('[data-open="habits"]')?.focus({preventScroll:true});
  } else if (data.chartDay) {
    model.chartDay = Number(data.chartDay);
    render();
    document.querySelector(`[data-chart-day="${data.chartDay}"]`)?.focus({preventScroll:true});
  } else if (data.date || data.period || data.calendar) {
    updateCalendarDate(data);
    const key = data.date ? "date" : data.period ? "period" : "calendar";
    document.querySelector(`[data-${key}="${data[key]}"]`)?.focus({preventScroll:true});
  } else if ("rest" in data || data.add) {
    const existing = calendarData(model.date);
    model.calendarEdits[dateKey(model.date)] = data.add ?
      {...existing,rest:false,plan:routines[Number(data.add)]} :
      {...existing,rest:!existing.rest,plan:undefined};
    if (dialog.open) dialog.close();
    render();
  } else if (data.filter) {
    model.trainingFilter = data.filter;
    dialog.close();
    render();
  }
});
document.addEventListener("submit",event=>{
  if(event.target.id === "time-form"){ event.preventDefault(); findByTime(); }
});
$("state").addEventListener("change",event=>selectState(event.target.value));
for (const id of ["mode","theme","emphasis","profile"]) {
  if ([...$(id).options].some(option=>option.value===params.get(id))) $(id).value = params.get(id);
  $(id).addEventListener("change",updateSettings);
}
window.addEventListener("hashchange",()=> {
  const id = location.hash.slice(1);
  if (id !== model.screen && presets[id]) selectScreen(id);
});
document.body.dataset.frame = String(params.get("frame")==="1");
$("gallery").innerHTML = ordered.map(id=>`<button type="button" data-pick="${id}"><img loading="lazy" src="assets/recent-screen-redesign/${id}.jpg" alt=""><span>${presets[id].name}</span></button>`).join("");
showGallery(params.has("gallery"));
updateSettings();
new ResizeObserver(paint).observe(device);
render(true);
if (presets[model.screen].states[params.get("state")]) selectState(params.get("state"));
