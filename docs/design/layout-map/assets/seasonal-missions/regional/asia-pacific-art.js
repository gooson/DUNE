/* Astra regional enamel studies · original Canvas vector relief, 2027. */
const asiaPacificEditions = [
['ae-national','사막의 항해','gold','사막 모래 능선 위 진주빛 다우선','dhow','#173a37',8],
['au-national','황금 와틀','gold','대륙의 붉은 암석과 황금 와틀 가지','wattle','#213e41',11],
['cn-fitness','비취의 기운','silver','옥빛 태극 동작과 흐르는 기운','taichi','#155a4d',0],
['cn-national','산하의 빛','gold','산맥을 따라 흐르는 만리장성의 능선','wall','#71222d',8],
['id-national','화산의 새벽','copper','누산타라 화산과 벼 이삭의 생명력','volcano','#234b45',6],
['in-republic','푸른 바퀴','gold','24개 살의 바퀴와 연꽃 기단','wheel','#243d67',24],
['in-independence','자유의 연','gold','하늘 높이 나는 세 빛깔의 전통 연','kite','#154a42',4],
['jp-foundation','새벽의 문','gold','붉은 도리이 너머 떠오르는 태양','torii','#242d44',6],
['jp-greenery','초록의 부채','gold','겹겹의 은행잎과 이끼빛 에나멜','ginkgo','#164b36',7],
['jp-marine','푸른 물결','silver','은빛 포말과 파도의 대칭적인 부조','wave','#123e65',0],
['jp-mountain','산의 정적','silver','눈 덮인 산과 겹겹의 능선','mountain','#264744',5],
['jp-sports','태양을 향한 질주','copper','붉은 해와 벚꽃 아래 달리는 선수와 운동장 궤적','runner','#512b41',8],
['kr-newyear','첫달의 소원','silver','달항아리와 매화가 전하는 새해의 소원','jar','#263d59',0],
['kr-march','자주독립','silver','독립문과 봄의 월계 가지','gate','#243e54',8],
['kr-children','바람의 놀이터','gold','오방색 바람개비와 작은 별','pinwheel','#25576a',6],
['kr-liberation','다시 피는 꽃','gold','해방의 햇빛을 머금은 무궁화','hibiscus','#293d51',5],
['kr-harvest','달빛의 결실','copper','보름달 아래 송편과 벼 이삭','harvest','#35452e',0],
['kr-foundation','하늘이 열린 날','gold','하늘을 여는 광선과 신단수','tree','#274b4b',10],
['kr-hangeul','소리의 탄생','gold','금속 활자로 새긴 한글 첫 자음과 모음','hangul','#32375c',4],
['kr-sports','모래판의 기백','gold','모래판 위에서 청홍 샅바를 맞잡은 두 씨름 선수','ssireum','#493c2c',10],
['my-national','붉은 히비스커스','gold','말레이시아 붕아 라야와 야자 잎','hibiscus','#253c62',12],
['nz-national','은빛 고사리','silver','남태평양의 은고사리와 남십자성','fern','#203b46',6],
['ph-national','섬들의 햇살','gold','여덟 갈래 태양 아래 펼쳐진 바다','sun','#254569',8],
['sa-national','오아시스의 밤','gold','사막 오아시스의 대추야자와 별','palm','#174b3a',8],
['sg-national','도시의 꽃','silver','반다 난초와 정원의 실루엣','orchid','#49335b',6],
['th-songkran','물의 축복','silver','은제 물그릇에서 피어나는 물방울','water','#1f5964',7],
['th-national','황금의 꽃비','gold','라차프륵 꽃 송이의 늘어진 가지','cassia','#4e354e',10],
['tr-national','튤립의 약속','copper','이즈니크 타일과 붉은 튤립','tulip','#184f61',8],
['tw-national','산과 매화','silver','옥산 능선 위 피어나는 매화','plum','#294967',5],
['vn-national','연꽃의 아침','gold','논의 곡선 위 피어나는 연꽃','lotus','#315344',6]
];
function renderAsiaPacific(canvas,e){
canvas.width=canvas.height=800;const c=canvas.getContext('2d');c.scale(2.22222,2.22222);c.translate(180,177);
const [id,name,material,concept,motif,bg,n]=e;const colors={gold:['#fff3ba','#c89442','#65401e'],silver:['#f6f8f0','#9baeb6','#405460'],copper:['#ffddbd','#c98260','#633b35']}[material];const [hi,mid,lo]=colors;
function grad(a=hi,b=mid,d=lo){const g=c.createLinearGradient(-110,-135,100,135);[[0,a],[.19,b],[.39,a],[.53,b],[.72,d],[.88,b],[1,a]].forEach(p=>g.addColorStop(...p));return g}const metal=grad();
function path(p,fill=metal,stroke=hi,w=1){c.beginPath();p.forEach((v,i)=>i?c.lineTo(...v):c.moveTo(...v));c.closePath();if(fill){c.fillStyle=fill;c.fill()}if(stroke){c.strokeStyle=stroke;c.lineWidth=w;c.stroke()}}
function line(p,col=metal,w=3){c.beginPath();p.forEach((v,i)=>i?c.lineTo(...v):c.moveTo(...v));c.strokeStyle=col;c.lineWidth=w;c.lineCap='round';c.lineJoin='round';c.stroke()}
function ellipse(x,y,rx,ry,fill=metal,rot=0,stroke=hi,w=1){c.beginPath();c.ellipse(x,y,rx,ry,rot,0,Math.PI*2);if(fill){c.fillStyle=fill;c.fill()}if(stroke){c.strokeStyle=stroke;c.lineWidth=w;c.stroke()}}
function curve(d,fill=metal,stroke=hi,w=1){const p=new Path2D(d);if(fill){c.fillStyle=fill;c.fill(p)}if(stroke){c.strokeStyle=stroke;c.lineWidth=w;c.stroke(p)}}
function rim(s){let p=[];for(let k=0;k<240;k++){let a=k*Math.PI/120-Math.PI/2;let r=n===0?143:n===4?134/(Math.max(Math.abs(Math.cos(a)),Math.abs(Math.sin(a)))**.43):143+7*Math.cos(n*a);p.push([Math.cos(a)*r*s,Math.sin(a)*r*s])}path(p,metal,hi,1)}
c.save();c.translate(0,7);c.shadowBlur=13;c.shadowColor='#0008';rim(1.04);c.restore();rim(1.02);rim(.97);c.save();c.scale(.91,.91);rim(1);c.restore();
c.beginPath();c.arc(0,0,126,0,Math.PI*2);let enamel=c.createRadialGradient(-55,-65,3,0,0,180);enamel.addColorStop(0,bg);enamel.addColorStop(1,'#091b29');c.fillStyle=enamel;c.fill();c.strokeStyle=lo;c.lineWidth=3;c.stroke();
for(let k=0;k<96;k++){let a=k*Math.PI/48;line([[Math.cos(a)*130,Math.sin(a)*130],[Math.cos(a)*136,Math.sin(a)*136]],k%4?lo:hi,k%4?.7:1.4)}
c.save();c.beginPath();c.arc(0,0,123,0,Math.PI*2);c.clip();for(let j=0;j<15;j++){ellipse(0,94+j*9,162,45,null,0,mid+'26',.6)}
for(let j=0;j<32;j++){let a=j*2.399;ellipse(Math.cos(a)*110,Math.sin(a)*110, .7,.7,hi+'55',0,null)}
c.shadowColor='#0009';c.shadowBlur=5;c.shadowOffsetY=3;
function leaf(x,y,r,angle,col=metal){c.save();c.translate(x,y);c.rotate(angle);curve(`M0 ${r} Q${-r*.85} 0 0 ${-r} Q${r*.85} 0 0 ${r}`,col);line([[0,-r*.75],[0,r*.8]],hi+'88',.7);c.restore()}
function flower(x,y,r,petals,col){for(let j=0;j<petals;j++){let a=j*Math.PI*2/petals;ellipse(x+Math.sin(a)*r*.48,y+Math.cos(a)*r*.48,r*.34,r*.59,grad(col,mid,lo),-a)}ellipse(x,y,r*.19,r*.19,metal);for(let j=0;j<9;j++){let a=j*.7;ellipse(x+Math.cos(a)*r*.19,y+Math.sin(a)*r*.19,1.4,1.4,hi)}}
function peaks(){path([[-119,66],[-48,-52],[-17,-11],[24,-83],[113,61],[110,90],[-110,90]],grad('#b5cfd0','#537d7d','#24404a'));path([[-48,-52],[-70,-11],[-48,-24],[-31,-14]],hi);path([[24,-83],[-2,-28],[23,-46],[47,-23]],hi);line([[-110,78],[-58,32],[-12,63],[55,8],[112,65]],mid,3)}
function waves(y=35){for(let j=0;j<4;j++)curve(`M-120 ${y+j*17} Q-85 ${y-25+j*17} -50 ${y+j*17} T20 ${y+j*17} T90 ${y+j*17} T160 ${y+j*17}`,null,j%2?mid:hi,2)}
function rice(x){line([[x,78],[x-8,15],[x-22,-36]],metal,2);for(let k=0;k<7;k++){ellipse(x-21+k*2,-29+k*12,4,9,metal,-.55);ellipse(x-11+k*2,-22+k*12,4,8,metal,.7)}}
if(motif==='dhow'){ellipse(45,-51,25,25,grad('#ffe8af','#b98b42','#715134'));path([[-120,70],[-52,39],[12,62],[79,37],[126,58],[126,104],[-120,104]],mid);path([[-75,39],[70,39],[43,63],[-49,63]],metal);line([[0,-84],[0,38]],metal,4);path([[-7,-76],[-64,28],[-7,28]],'#f3e9c7');path([[4,-73],[59,27],[4,27]],grad());waves(83)}
if(motif==='wattle'){path([[-102,44],[-78,0],[-44,-11],[-11,-5],[12,29],[78,45],[88,78],[-112,78]],grad('#edb078','#a35c3a','#663d2c'));line([[63,67],[41,-15],[19,-82]],metal,3);for(let j=0;j<7;j++){leaf(40-j*3,28-j*15,16,-.8,'#768d59');ellipse(58-j*4,16-j*14,7,7,'#e6ba50')}}
if(motif==='taichi'){ellipse(-9,-66,13,13,metal);curve('M-11 -44 Q-28 -11 -6 12',null,metal,13);line([[-6,12],[-48,43],[-79,48]],metal,12);line([[-6,12],[26,48],[27,75]],metal,12);curve('M-14 -33 Q-46 -44 -65 -18',null,metal,10);curve('M-13 -34 Q19 -9 59 -26',null,metal,10);ellipse(7,-8,91,91,null,0,mid,2);curve('M-65 72 Q-9 110 70 48',null,hi,2)}
if(motif==='runner'){ellipse(41,-40,64,64,grad('#e9a38a','#bc4c50','#712c43'),0,'#f2bc9a',1);for(let j=0;j<3;j++)curve(`M-112 ${75+j*10} Q-13 ${44+j*10} 111 ${76+j*10}`,null,mid,1.3);flower(-70,-65,14,5,'#f5cbd3');flower(-91,-29,9,5,'#f5cbd3');leaf(-51,-84,8,-.6,'#e9b6c6');ellipse(12,-65,14,14,metal);line([[6,-43],[-17,-9],[22,18],[51,64]],metal,14);line([[-17,-9],[-42,30],[-70,53]],metal,12);line([[2,-35],[35,-19],[65,-47]],metal,10);line([[-1,-34],[-35,-50],[-64,-28]],metal,10);for(let k=0;k<3;k++)curve(`M-96 ${-41+k*13} Q-120 75 69 85`,null,k?mid:hi,1.5)}
if(motif==='wall'){peaks();path([[-108,61],[-72,21],[-26,40],[4,-3],[48,11],[80,-47],[92,-40],[59,29],[13,15],[-16,58],[-68,39],[-100,79]],metal);for(let k=0;k<8;k++){let x=-98+k*25,y=54-k*8;path([[x,y],[x,y-17],[x+5,y-17],[x+5,y-10],[x+12,y-10],[x+12,y-17],[x+17,y-17],[x+17,y+4]],metal)}}
if(motif==='volcano'){ellipse(0,-61,31,31,grad('#ffd49c','#d77b51','#884e3c'));path([[-115,74],[-34,-42],[-9,-30],[12,-44],[107,72]],grad('#b4cdb8','#56816e','#264b4a'));path([[-34,-42],[-9,-30],[12,-44],[30,-18],[-7,-8]],'#d77f52');rice(-84);rice(84)}
if(motif==='wheel'){ellipse(0,-15,66,66,null,0,metal,7);for(let k=0;k<24;k++){let a=k*Math.PI/12;line([[Math.cos(a)*12,-15+Math.sin(a)*12],[Math.cos(a)*61,-15+Math.sin(a)*61]],metal,2)}ellipse(0,-15,12,12,metal);for(let k=-2;k<=2;k++)leaf(k*24,71,20,k*.4,'#b88c57')}
if(motif==='kite'){path([[0,-96],[66,-27],[3,40],[-63,-27]],metal);path([[0,-89],[-56,-27],[1,-27]],'#e8a15b');path([[0,-26],[58,-26],[3,34]],'#3f887b');line([[0,-87],[3,37]],hi,2);curve('M3 39 C-30 67 45 69 8 96',null,metal,2);for(let j=0;j<3;j++)path([[2+j*3,50+j*15],[-10+j*3,47+j*15],[14+j*3,61+j*15]],'#e2bb74')}
if(motif==='torii'){ellipse(0,-30,61,61,'#c8574d');line([[-69,-70],[-51,-61],[51,-61],[69,-70]],metal,12);line([[-63,-37],[63,-37]],metal,9);line([[-43,-59],[-49,70]],metal,13);line([[43,-59],[49,70]],metal,13);line([[-2,-58],[-2,-38]],metal,7);path([[-65,69],[65,69],[75,80],[-75,80]],metal)}
if(motif==='ginkgo'){for(let j=-1;j<=1;j++){c.save();c.translate(j*35,j?20:-20);c.rotate(j*.7);curve('M0 49 Q-88 -17 -49 -59 Q-20 -82 0 -60 Q20 -82 49 -59 Q88 -17 0 49',grad('#d1e498','#7fba6d','#325e42'));for(let k=-4;k<=4;k++)line([[0,49],[k*11,-51-Math.abs(k)*2]],hi+'88',.8);c.restore()}}
if(motif==='wave'){curve('M-113 70 C-40 76 -58 -60 25 -75 C90 -90 113 -20 66 7 C81 -35 41 -51 16 -12 C-10 30 18 86 106 65 L107 94 L-115 94Z',grad('#b4e8ee','#3a8cac','#183d68'));for(let j=0;j<8;j++)ellipse(22+j*8,-64+Math.sin(j*.7)*10,5,8,'#dfefec',j*.3);waves(61)}
if(motif==='mountain'){ellipse(67,-65,19,19,metal);peaks()}
if(motif==='jar'){curve('M-28 -61 L28 -61 L25 -43 C86 -12 77 70 29 79 L-29 79 C-77 70 -86 -12 -25 -43Z',grad('#fffff1','#d3dad6','#72868c'));ellipse(0,-61,28,6,mid);line([[43,61],[66,8],[51,-40],[76,-79]],metal,3);flower(53,-44,15,5,'#f4bbbd');flower(74,-76,12,5,'#fff1dc')}
if(motif==='gate'){path([[-68,78],[-68,-21],[-48,-21],[-48,-53],[48,-53],[48,-21],[68,-21],[68,78],[35,78],[35,14],[-35,14],[-35,78]],metal);path([[-66,-54],[0,-86],[66,-54]],metal);for(let x of [-57,57])for(let j=0;j<6;j++)line([[x-9,-7+j*14],[x+9,-7+j*14]],lo,1);curve('M-35 17 Q0 -33 35 17',null,hi,3);line([[-83,83],[83,83]],metal,6)}
if(motif==='pinwheel'){line([[0,1],[0,91]],metal,7);const cols=['#ce5d56','#e6bb5a','#6fa8bc','#81ad92'];for(let j=0;j<4;j++){c.save();c.rotate(j*Math.PI/2);path([[0,0],[0,-87],[65,-53]],grad(cols[j],mid,lo));path([[0,0],[65,-53],[30,8]],cols[(j+1)%4]);c.restore()}ellipse(0,0,10,10,metal)}
if(motif==='hibiscus'){leaf(-59,45,35,-.9,'#618e70');leaf(55,46,28,.8,'#618e70');if(id.startsWith('kr')){flower(0,-16,73,5,'#f0c1d4')}else{flower(-21,-34,57,5,'#d95e68');flower(43,30,34,5,'#d95e68');leaf(56,-51,26,.8,'#618e70')}curve('M0 -7 Q30 -20 26 -67',null,metal,4);ellipse(26,-67,6,5,hi)}
if(motif==='harvest'){ellipse(0,-35,54,54,grad('#fff0b9','#d4ad67','#7b5d39'));for(let x of [-26,27])curve(`M${x-24} 55 Q${x-6} 7 ${x+25} 55 Q${x} 79 ${x-24} 55`,grad('#f8ead0',x<0?'#a8bd96':'#d7c3aa','#7b8671'));rice(-84);rice(84)}
if(motif==='tree'){for(let k=0;k<13;k++){let a=Math.PI+k*Math.PI/12;line([[Math.cos(a)*70,-20+Math.sin(a)*70],[Math.cos(a)*105,-20+Math.sin(a)*105]],metal,2)}curve('M-12 80 L-7 -39 L7 -39 L13 80Z',metal);for(let j=0;j<9;j++){let a=j*2.4;leaf(Math.cos(a)*40,-30+Math.sin(a)*40,30,a,'#89ad8b')}line([[-65,82],[65,82]],metal,4)}
if(motif==='hangul'){path([[-81,-82],[64,-82],[79,-67],[79,78],[-81,78]],grad('#f0ddb1','#bb9e71','#735d43'));for(let x of [-65,64])line([[x,-65],[x,65]],lo,1);c.shadowBlur=0;c.font='600 61px serif';c.textAlign='center';c.fillStyle=bg;c.fillText('한',-20,-8);c.fillText('글',25,54);for(let j=0;j<4;j++)line([[-54+j*28,-61],[-54+j*28,-42]],lo,1)}
if(motif==='ssireum'){
ellipse(0,63,99,31,grad('#edcf95','#b58a4f','#76532e'),0,hi,2);
ellipse(0,63,86,23,null,0,lo,1);
for(let j=0;j<35;j++){let a=j*2.399,r=25+(j%6)*10;ellipse(Math.cos(a)*r,64+Math.sin(a)*r*.23,.7,.7,lo,0,null)}
// Two wrestlers in the traditional joined grip, blue and red satba belts.
ellipse(-25,-56,15,17,metal,-.32);ellipse(24,-55,15,17,metal,.32);
curve('M-34 -33 Q-58 -9 -44 19 L-14 20 Q-8 -1 -18 -29Z',metal);
curve('M34 -33 Q58 -9 44 19 L14 20 Q8 -1 18 -29Z',metal);
line([[-39,19],[-68,38],[-77,66],[-52,69]],metal,13);
line([[-17,18],[-12,42],[3,65],[21,65]],metal,12);
line([[39,19],[63,37],[73,66],[51,70]],metal,13);
line([[17,18],[12,40],[-4,60],[-22,61]],metal,12);
curve('M-27 -25 Q-8 -8 28 10',null,metal,11);
curve('M28 -25 Q8 -6 -29 11',null,metal,11);
curve('M-46 8 Q-32 20 -14 11',null,'#548fbd',8);
curve('M14 11 Q32 20 46 8',null,'#d47164',8);
line([[-29,18],[-35,34]],'#548fbd',6);line([[29,18],[35,34]],'#d47164',6);
curve('M-83 -25 Q-82 -60 -53 -82',null,mid,1.5);
curve('M83 -25 Q82 -60 53 -82',null,mid,1.5);
}
if(motif==='track'){for(let j=0;j<5;j++){c.beginPath();c.roundRect(-86+j*11,-66+j*11,172-j*22,139-j*22,60-j*10);c.strokeStyle=j===0?metal:j%2?hi:mid;c.lineWidth=j===0?7:2;c.stroke()}line([[-77,62],[43,-58]],metal,8);path([[31,-65],[65,-76],[57,-42]],metal)}
if(motif==='fern'){curve('M-42 84 Q36 12 27 -87',null,metal,4);for(let j=0;j<10;j++){let y=65-j*15,x=-24+j*6-j*j*.25;leaf(x-14,y-8,21-j*.7,-.8,metal);leaf(x+14,y-4,21-j*.7,.8,metal)}for(let [x,y]of [[-69,-55],[78,-36],[82,28],[59,-76]]){line([[x-4,y],[x+4,y]],hi,2);line([[x,y-4],[x,y+4]],hi,2)}}
if(motif==='sun'){for(let k=0;k<8;k++){let a=k*Math.PI/4;c.save();c.translate(0,-20);c.rotate(a);path([[-6,-42],[0,-83],[6,-42]],metal);c.restore()}ellipse(0,-20,35,35,metal);waves(49)}
if(motif==='palm'){curve('M-13 85 Q16 16 0 -36',null,metal,12);for(let k=-3;k<=3;k++){c.save();c.translate(0,-40);c.rotate(k*.46);curve('M0 0 Q-9 -57 0 -77 Q27 -42 0 0',grad('#c6d199','#63977a','#295c47'));c.restore()}for(let j=0;j<6;j++)line([[-7+j*.7,65-j*13],[6+j*.4,68-j*13]],lo,2);waves(89)}
if(motif==='orchid'){flower(0,-24,72,5,'#dab6eb');curve('M-27 -7 Q0 -37 27 -7 L13 31 L-13 31Z',grad('#faf1dd','#dc789e','#764269'));ellipse(0,-11,9,10,hi);leaf(-48,67,32,-1,'#72a998');leaf(44,69,32,1,'#72a998')}
if(motif==='water'){ellipse(0,28,77,15,metal);curve('M-76 28 Q-67 78 0 82 Q67 78 76 28 Q0 61 -76 28',metal);ellipse(0,28,65,9,'#5295a7');for(let [x,y,r]of [[0,-60,24],[-46,-25,13],[47,-18,16]])curve(`M${x} ${y-r} Q${x-r*1.8} ${y+r} ${x} ${y+r} Q${x+r*1.8} ${y+r} ${x} ${y-r}`,grad('#d3f0ee','#69afc0','#335c8c'));for(let j=0;j<8;j++)line([[-51+j*14,56],[-45+j*13,68]],lo,1)}
if(motif==='cassia'){line([[-51,-80],[10,-50],[49,-16],[61,65]],metal,3);for(let j=0;j<7;j++){let x=-49+j*17,y=-61+j*17;line([[x,y],[x-10,y+38]],metal,1.5);flower(x-10,y+34,22-j,5,'#f7da66')}}
if(motif==='tulip'){for(let j=0;j<4;j++){c.save();c.rotate(j*Math.PI/2);path([[-15,-108],[0,-87],[15,-108],[0,-119]],'#7aa9b0');c.restore()}line([[0,76],[0,-15]],metal,5);leaf(-24,40,36,-.8,'#659787');leaf(25,55,33,.8,'#659787');curve('M-48 -68 L-18 -45 L0 -91 L19 -45 L48 -68 Q45 10 0 4 Q-45 10 -48 -68',grad('#ee9a87','#b64e50','#6b283a'))}
if(motif==='plum'){peaks();line([[-68,72],[-45,14],[-10,-21],[47,-65]],metal,4);flower(48,-65,27,5,'#f1ece0');flower(-11,-24,24,5,'#f1ece0');flower(-47,11,16,5,'#f1ece0')}
if(motif==='lotus'){for(let j=-2;j<=2;j++)leaf(j*20,-12+Math.abs(j)*12,49,j*.44,grad('#f1c5c0','#b76b78','#634258'));ellipse(0,55,79,13,'#598879');line([[-68,55],[68,55]],hi,1);waves(77)}
c.restore();c.shadowBlur=0;c.shadowOffsetY=0;
// Recessed maker's mark stays constant across the regional edition.
curve('M-65 101 Q0 116 65 101 L59 117 Q0 132 -59 117Z',grad());c.font='600 7px -apple-system,sans-serif';c.textAlign='center';c.fillStyle=lo;c.fillText('D U N E   ·   2 0 2 7',0,117);
const glint=c.createLinearGradient(-120,-110,100,80);glint.addColorStop(0,'#ffffff22');glint.addColorStop(.45,'#ffffff00');c.beginPath();c.arc(0,0,124,0,Math.PI*2);c.fillStyle=glint;c.fill();
return canvas;
}
if(typeof window!=='undefined'){window.asiaPacificEditions=asiaPacificEditions;window.renderAsiaPacific=renderAsiaPacific}
