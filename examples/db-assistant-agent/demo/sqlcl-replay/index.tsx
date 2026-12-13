import { useLayoutEffect, useRef, useState, type ReactNode } from 'react';
import { flushSync } from 'react-dom';
import { Stage, Window, type Act } from '../../kit';
import evidence from './evidence.json';
import './terminal.css';

const query = new URLSearchParams(location.search);
const text = (english: string, korean: string) => query.get('lang') === 'ko' ? korean : english;
const callAgent = "EXEC :outputs := DBMS_AI_AGENT.EXECUTE_AGENT(agent_name => 'DB_ASSISTANT_V1', inputs => :inputs, traces => :traces);";
const printOutputs = 'PRINT outputs';
const question = text('Our screens are slow. Over the next minute, show the five SQL statements with the largest elapsed-time increase and how many times each ran.',
  '업무 화면이 느립니다. 지금부터 1분간 경과 시간이 가장 많이 늘어난 SQL 5개와 각각의 실행 횟수를 알려주세요.');
const followup = text('In that measurement, did the first-ranked SQL run often or take longer per execution? Compare it with the other rows.',
  '방금 측정에서 1위 SQL은 자주 실행됐나요, 한 번에 오래 걸렸나요? 다른 SQL과 비교해 주세요.');
const setQuestion = (value: string) => "EXEC :question := '" + value + "';";
const observed = evidence.measurement;
const rows = observed.rows;
const num = (n: number) => n.toLocaleString('en-US', { maximumFractionDigits: 6 });
const utc = (stamp: string) => stamp.slice(11, 23);
const ramp = (t: number, start: number, end: number) =>
  Math.max(0, Math.min(1, (t - start) / (end - start)));
const ease = (n: number) => n * n * (3 - 2 * n);
const blink = (t: number) => t % 1 < .60;

const marks: [number, string][] = [
  [0, 'command'], [6.65, 'partial'], [9.2, 'review-21'], [15, 'retry'],
  [16.65, 'review-22'], [21.3, 'sampling'], [23.6, 'ranking'], [32.05, 'history'],
];
async function play(act: Act<{ time: number }>) {
  const start = performance.now() - 1000 * Number(query.get('from') || 0);
  let next = 0;
  while (true) {
    const time = Math.min(35, (performance.now() - start) / 1000);
    while (next < marks.length && time >= marks[next][0]) act.mark(marks[next++][1]);
    act.put({ time });
    if (time >= 35) return;
    await act.wait(32);
  }
}

// Open the whole returned excerpt together; the expanding line space scrolls older commands up.
function Insert({ time, at, children }: { time: number; at: number; children: ReactNode }) {
  if (time < at) return null;
  return <div className="insert" style={{ gridTemplateRows: ease(ramp(time, at, at + .22)) + 'fr' }}>
    <div><div className="printed">{children}</div></div>
  </div>;
}

function Command({ value = '', time, begin, end, enter, focused = true }: {
  value?: string; time: number; begin: number; end: number; enter: number; focused?: boolean;
}) {
  const typed = value.slice(0, Math.floor(value.length * ramp(time, begin, end)));
  const editing = focused && time < enter;
  const key = time >= enter && time < enter + .22 ? '↵' : '';
  const tokens = typed.split(/('[^']*'?|DBMS_AI_AGENT\.EXECUTE_AGENT|:\w+|\(\w*)/g);
  return <div className="cmd"><samp><b>SQL&gt;</b><code>{tokens.map((token, i) => <span key={i} className={token.startsWith("'") ? 'literal' :
      token.startsWith(':') ? 'bind' : token.startsWith('DBMS_AI_AGENT') ? 'api' :
      token.startsWith('(') ? 'argument' : undefined}>{token}</span>)}<i aria-hidden="true"
    style={{ opacity: editing && (blink(time) || (time > begin && time <= end)) ? 1 : 0 }}/></code>
    {key && <kbd>{key}</kbd>}</samp></div>;
}

// SQLcl prints the function return only when the operator asks for the output bind.
function DirectRun({ time, begin, end, enter, printAt, printEnd, printEnter, sample = false }: {
  time: number; begin: number; end: number; enter: number;
  printAt: number; printEnd: number; printEnter: number; sample?: boolean;
}) {
  if (time < begin) return null;
  return <>
    <Command time={time} value={callAgent} begin={begin} end={end} enter={enter}/>
    {sample && time >= enter + .25 && time < printAt &&
      <div className="elapsed">{text('… 1 minute later', '… 1분 후')}</div>}
    {time >= printAt && <Command time={time} value={printOutputs} begin={printAt} end={printEnd} enter={printEnter}/>}
  </>;
}

function Assemble({ history = false, retry = false }: { history?: boolean; retry?: boolean }) {
  return <aside className="assembly">
    <span>{text('Build :inputs', '입력 조립 · :inputs')}</span>
    <code>{history ? 'executed_queries → conversation_context' :
      retry ? text('progress_context · new request_id', 'progress_context · 새 request_id') :
      ':question → request.question'}</code>
  </aside>;
}

function Pending({ second = false }: { second?: boolean }) {
  const attempt = second ? evidence.afterFirstApproval : evidence.initial;
  return <div className="output">
    <div className="meta"><strong className="partial">{attempt.status}</strong><span>RUN_TASK → {attempt.tool}</span></div>
    <div className="pending-note">{text('Pending DBA review', 'DBA 승인 대기')}</div>
    {attempt.requests.map(r => <div className="req" key={r.request_id}>
      <b>#{r.request_id}</b><code>{r.column}</code><span>{r.column === 'ELAPSED_TIME' ?
        text('rank by time added', '경과 시간으로 순위 계산') : text('count executions', '실행 횟수 확인')}</span>
    </div>)}
  </div>;
}

function Ranking() {
  return <div className="output result">
    <div className="meta"><strong>{observed.status}</strong><span>{observed.tool} · {text('1 call', '도구 호출 1회')}</span></div>
    <div className="timestamps">{utc(observed.started_at)} → {utc(observed.ended_at)} UTC</div>
    <table><thead><tr><th>{text('SQL alias', 'SQL 별칭')}</th>
      <th>{text('Elapsed +s', '경과 시간 +초')}</th><th>{text('Executions', '실행 횟수')}</th></tr></thead>
      <tbody>{rows.map((r, i) => <tr key={r.alias}><td><small>{i + 1}</small>{r.alias}</td>
        <td>{num(r.elapsed_seconds)}</td><td>{num(r.executions)}</td></tr>)}</tbody></table>
  </div>;
}

function perRun(row: typeof rows[number]) {
  if (!row.executions) return '—';
  const ms = 1000 * row.elapsed_seconds / row.executions;
  return '≈' + ms.toFixed(ms < 1 ? 3 : 2) + text(' ms/run', ' ms/회');
}

function History() {
  return <div className="output history">
    <div className="meta"><strong>{evidence.followup.status}</strong><span>origin = {evidence.followup.origin}</span></div>
    <div className="calls">tool_calls = <b>{evidence.followup.tool_calls}</b><span>{text('Previous measurement', '직전 측정 재사용')}</span></div>
    <div className="comparison">{rows.slice(0, 2).map(r =>
      <div key={r.alias}><b>{r.alias}</b><span>{num(r.executions)}{text(' runs', '회')}</span>
        <strong>{perRun(r)}</strong></div>)}</div>
    <div className="insight">{text('A took longer per run than B. C–E ran less often.',
      'A는 B보다 건당 시간이 길고, C–E보다 자주 실행됐습니다.')}</div>
  </div>;
}

function Reviewer({ time, second }: { time: number; second: boolean }) {
  const start = second ? 16.65 : 9.2;
  const local = time - start, end = second ? 3.72 : 4.12;
  if (local < 0 || local > end) return null;
  const visible = ease(ramp(local, 0, .28)) * (1 - ease(ramp(local, end - .26, end)));
  const id = evidence.initial.requests[second ? 1 : 0].request_id;
  return <div className="reviewer" style={{ opacity: visible, transform: 'translateY(' + (1 - visible) * 24 + 'px)' }}>
    <Window chrome="terminal" title={text('SQLcl   /   DBA review','SQLcl   /   DBA 승인')}>
      <Command value={"EXEC DBA_DICT_REVIEW(" + id + ", 'APPROVED', 'Reviewed')"} time={local} begin={.30} end={1.74} enter={1.85}/>
      {local >= 2.02 && <div className="receipt">PL/SQL procedure successfully completed.</div>}
      {local >= 2.08 && <Command value="COMMIT;" time={local} begin={2.14} end={2.57} enter={2.70}/>}
      {local >= 2.81 && <div className="receipt">Commit complete.</div>}
      {local >= 2.86 && <Command time={local} begin={3} end={4} enter={99}/>}
    </Window>
  </div>;
}

function scrollToPrompt(view: HTMLElement, feed: HTMLElement) {
  const offset = Math.max(0, feed.offsetHeight - view.clientHeight);
  feed.style.transform = 'translateY(-' + offset + 'px)';
  view.classList.toggle('scrolled', offset > 0);
}

function Screen({ time, compact }: { time: number; compact: boolean }) {
  const viewport = useRef<HTMLDivElement>(null);
  const transcript = useRef<HTMLDivElement>(null);
  useLayoutEffect(() => {
    const view = viewport.current, feed = transcript.current;
    if (!view || !feed) return;
    const align = () => scrollToPrompt(view, feed);
    align();
    const observer = new ResizeObserver(align);
    observer.observe(view); observer.observe(feed);
    return () => observer.disconnect();
  }, []);
  useLayoutEffect(() => {
    const view = viewport.current, feed = transcript.current;
    if (view && feed) scrollToPrompt(view, feed);
  }, [time]);

  const reviewing = (time >= 9.2 && time < 13.32) || (time >= 16.65 && time < 20.37);
  const followQuestion = time >= 27.35;
  return <>
    <Window chrome="terminal" className="runtime" lights={reviewing ? 'grey' : 'color'} title={text('SQLcl   /   Runtime user', 'SQLcl   /   실행 계정')}>
      <div className="scope"><label>{followQuestion ? text('Follow-up', '후속 질문') : text('Request', '업무 질문')}</label>
        <span>{followQuestion ? text('Why did the first SQL rank highest?', '1위 SQL은 왜 1위인가요?') :
          compact ? text('Top 5 by elapsed time added in 1 min · runs?', '1분 경과 시간 증가 상위 SQL 5개와 실행 횟수는?') :
          text('Which 5 SQL added the most elapsed time in 1 min? How many runs?',
            '화면이 느립니다. 1분간 경과 시간 증가 상위 SQL 5개와 실행 횟수는?')}</span></div>
      <div className="viewport" ref={viewport}><div className="transcript" ref={transcript}>
        <section>
          <Command time={time} value={setQuestion(question)} begin={.12} end={1.8} enter={2.13}/>
          {time >= 2.22 && <Assemble/>}
          <DirectRun time={time} begin={2.64} end={4.62} enter={5.55} printAt={5.92} printEnd={6.27} printEnter={6.42}/>
          <Insert time={time} at={6.65}><Pending/></Insert>
        </section>
        <section>{time >= 13.34 && <Assemble retry/>}
          <DirectRun time={time} begin={13.43} end={14.13} enter={14.28} printAt={14.46} printEnd={14.68} printEnter={14.78}/>
          <Insert time={time} at={15}><Pending second/></Insert>
        </section>
        <section>{time >= 20.38 && <Assemble retry/>}
          <DirectRun time={time} begin={20.45} end={21.09} enter={21.25} printAt={22.85} printEnd={23.24} printEnter={23.37} sample/>
          <Insert time={time} at={23.6}><Ranking/></Insert>
        </section>
        <section>{followQuestion && <Command time={time} value={setQuestion(followup)} begin={27.42} end={28.63} enter={29}/>}
          {time >= 29.1 && <Assemble history/>}
          <DirectRun time={time} begin={29.44} end={30.58} enter={31.12} printAt={31.32} printEnd={31.7} printEnter={31.85}/>
          <Insert time={time} at={32.05}><History/></Insert>
        </section>
        {time >= 32.31 && <Command time={time} begin={35} end={36} enter={99}/>}
      </div></div>
    </Window>
    <div className="replay">{text('Replay · $.result excerpts', '검증 재현 · $.result 발췌')}</div>
    <Reviewer time={time} second={false}/><Reviewer time={time} second/>
  </>;
}

// This seek hook renders the same UI as normal playback, including the cursor and scroll.
declare global { interface Window { seekSqlclReplay?: (seconds: number) => void } }
export default function SqlclReplay() {
  const manual = query.has('frames');
  const [frame, setFrame] = useState(0);
  useLayoutEffect(() => {
    if (!manual) return;
    window.seekSqlclReplay = seconds => flushSync(() => setFrame(seconds));
    return () => { delete window.seekSqlclReplay; };
  }, [manual]);
  return <Stage width={640} height={360} compact={{ below: 480, width: 390, height: 306 }}
    initial={{ time: 0 }} poster={{ time: 26 }} script={manual ? undefined : play} play="once"
    className="sqlcl-replay" theme="dark" accent="#aee6a5">
    {(s, _rect, layout) => <Screen time={manual ? frame : s.time} compact={layout === 'compact'}/>}
  </Stage>;
}
