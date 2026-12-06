// Observer-only analysis: saved JSON receipts only, never current simulation rules.
// node facial_communication_analyze.cjs RUN_ROOT OUTPUT_JSON [BASELINE_ROOT]
// node facial_communication_analyze.cjs --self-test
'use strict';
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const ORDINARY=['negotiation:','negotiation-wait:','future-proposal:','future-consent:'];
const CLASSROOM=['initial-teaching-runtime:','social-teaching-course:','social-vocabulary-training:','initial-social-training:'];
const WRAPPERS=['communication-face:','negotiation-question:','negotiation-lesson:','teaching-choice:'];
const read=file=>JSON.parse(fs.readFileSync(file,'utf8').replace(/^\uFEFF/,''));
const stable=value=>JSON.stringify(value,(_key,item)=>item&&typeof item==='object'&&!Array.isArray(item)?
  Object.fromEntries(Object.entries(item).sort(([a],[b])=>a.localeCompare(b))):item);
const add=(counter,key,amount=1)=>counter[key]=(counter[key]??0)+amount;
function tally(rows,key){const answer={};for(const row of rows)add(answer,key(row));return answer;}
function origin(source){
  let text=String(source??'');
  for(let depth=0;depth<8;depth++){
    if(ORDINARY.some(prefix=>text.startsWith(prefix)))return 'ordinary';
    if(CLASSROOM.some(prefix=>text.startsWith(prefix)))return 'classroom';
    const prefix=WRAPPERS.find(candidate=>text.startsWith(candidate));
    if(!prefix)break;text=text.slice(prefix.length);
  }
  return 'unclassified';
}
const channel=(snapshot,actor)=>snapshot.incidental_items?.[actor]?.negotiation_language;
const memory=(snapshot,actor)=>snapshot.incidental_items?.[actor]?.alphabet_language?.symbol_mb?.memory;
function store(snapshot,actor,name){
  const communication=channel(snapshot,actor);
  if(name==='channel')return communication;
  if(name==='repair')return communication?.repair_learning;
  if(name==='observation')return communication?.observational_learning;
  if(name==='face')return communication?.facial_communication??communication?.facial_repair;
  if(name==='symbol')return memory(snapshot,actor);
  throw Error('unknown store '+name);
}
function counterCoverage(counters,rows,events){
  return Object.fromEntries(events.map(event=>{
    const saved=rows.filter(row=>row.event===event).length;
    const expected=counters==null?null:(counters[event]??0);
    if(expected!==null&&(!Number.isSafeInteger(expected)||expected<0))throw Error('invalid counter '+event);
    return [event,{cumulative:expected,saved_unique:saved,
      missing_records:expected===null?null:Math.max(0,expected-saved),
      complete:expected===null?null:expected===saved}];
  }));
}
function collect(result,actors){
  const names=['channel','repair','observation','face','symbol'];
  const maps=Object.fromEntries(names.map(name=>[name,new Map()]));
  const snapshotSizes=[];
  for(const [index,snapshot]of [...result.daily,result].entries())for(const actor of actors){
    const sizes={snapshot:index<result.daily.length?index+1:'final',actor};
    for(const name of names){
      const saved=store(snapshot,actor,name)?.records??[];sizes[name]=saved.length;
      for(const record of saved){
        if(name==='symbol'&&record.event!=='name_used')continue;
        const identity=name==='channel'&&record.source!=null?[actor,record.event,record.source,record.peer]:
          name==='symbol'?[actor,record.event,record.source,record.role,record.word,record.ref]:[actor,record];
        const key=stable(identity),row={actor,...record},prior=maps[name].get(key);
        if(prior){assert.deepEqual(prior,row,'conflicting '+name+' receipt');continue;}
        maps[name].set(key,row);
      }
    }
    snapshotSizes.push(sizes);
  }
  const rows=Object.fromEntries(names.map(name=>[name,[...maps[name].values()].sort((a,b)=>
    (a.us??0)-(b.us??0)||a.actor.localeCompare(b.actor)||String(a.source??'').localeCompare(String(b.source??'')))]));
  return {rows,snapshotSizes};
}
function compact(row,day){
  if(row==null)return null;
  const keys=['actor','event','source','peer','us','text','word','ref','status','intent','interpreted_ref','interpreted_concept','role'];
  return {...Object.fromEntries(keys.filter(key=>row[key]!==undefined).map(key=>[key,row[key]])),
    day:Number.isSafeInteger(row.us)?day(row.us):null,
    ...(row.reaction?.form?{form:row.reaction.form}:{}),
    ...(row.selection?.method?{choice:row.selection.method}:{}),
    ...(row.record?.selection?.method?{choice:row.record.selection.method}:{})};
}
function collectEpisodes(result,actors){
  const episodes=new Map();
  for(const snapshot of [...result.daily,result])for(const actor of actors){
    for(const episode of snapshot.facial_communication_repair?.actors?.[actor]?.episodes??[]){
      const id=episode.id??episode.source;if(id==null)throw Error('facial episode missing id/source');
      const key=stable([actor,id]),prior=episodes.get(key);
      if(prior)for(const field of ['id','source','created_us','peer','form']){
        if(prior[field]!=null&&episode[field]!=null)assert.deepEqual(prior[field],episode[field],'changed episode '+field);
      }
      episodes.set(key,{...prior,...episode,actor});
    }
  }
  return [...episodes.values()].sort((a,b)=>(a.created_us??0)-(b.created_us??0)||a.actor.localeCompare(b.actor));
}
function analyzeData(input,result,runRoot='<memory>'){
  const dayUs=input.clock?.day_us;
  if(!Number.isSafeInteger(dayUs)||dayUs<=0)throw Error('positive safe-integer clock.day_us required');
  if(!Array.isArray(result.daily))throw Error('result.daily must be saved daily snapshots');
  const actors=[...new Set([...(input.scene?.experimental_actor_ids??[]),...Object.keys(result.incidental_items??{}),
    ...Object.keys(result.facial_communication_repair?.actors??{})])].sort();
  const day=us=>{if(!Number.isSafeInteger(us)||us<0)throw Error('invalid event microseconds');return Math.floor(us/dayUs)+1;};
  const {rows,snapshotSizes}=collect(result,actors);
  const episodes=collectEpisodes(result,actors);
  const savedChannelIndex=new Map(rows.channel.map(row=>[stable([row.actor,row.event,row.source,row.peer]),row]));
  const ownUses=new Map(rows.symbol.filter(row=>row.role==='spoken').map(row=>[stable([row.actor,row.source,row.word,row.ref]),row]));
  function receiverOf(spoken){return savedChannelIndex.get(stable([spoken.peer,'received',spoken.source,spoken.actor]));}
  function futureUse(learned,originalSource,runtimeUses=[]){
    const supplied=(Array.isArray(runtimeUses)?runtimeUses:[runtimeUses]).filter(Boolean);
    const rejected=[];
    const spokenCandidates=rows.channel.filter(row=>row.actor===learned.actor&&row.event==='spoken'&&
      row.us>learned.us&&row.source!==originalSource&&row.source!==learned.source&&row.text===learned.text);
    const evidence=spokenCandidates.map(spoken=>{
      const received=receiverOf(spoken),ownRef=ownUses.get(stable([learned.actor,spoken.source,spoken.text,learned.ref]));
      const understood=received?.status==='interpreted'&&received.text===spoken.text&&
        received.interpreted_concept!=null&&received.interpreted_concept===spoken.intent&&spoken.status==='understood';
      return {source:spoken.source,us:spoken.us,day:day(spoken.us),origin:origin(spoken.source),
        text:spoken.text,ref:ownRef?.ref??null,peer:spoken.peer,understood,
        exact_own_ref:!!ownRef,provenance:'joined_saved_spoken_received_and_own_ref',
        receiver_receipt_retained:!!received,receiver:compact(received,day),spoken:compact(spoken,day)};
    });
    for(const runtimeUse of supplied){
      const usable=Number.isSafeInteger(runtimeUse.us)&&runtimeUse.us>learned.us&&
        runtimeUse.source&&runtimeUse.source!==originalSource&&runtimeUse.source!==learned.source;
      if(!usable){rejected.push({source:runtimeUse.source??null,reason:'not_a_new_post_learning_source'});continue;}
      const spoken=rows.channel.find(row=>row.actor===learned.actor&&row.event==='spoken'&&row.source===runtimeUse.source);
      const received=spoken?receiverOf(spoken):null;
      if(received&&runtimeUse.understood===true)assert.equal(received.status,'interpreted','runtime success conflicts with receiver');
      const text=runtimeUse.text??runtimeUse.word;
      const ownRef=runtimeUse.ref===learned.ref&&text===learned.text;
      evidence.push({...runtimeUse,day:day(runtimeUse.us),origin:origin(runtimeUse.source),text,
        exact_own_ref:ownRef,understood:runtimeUse.understood===true,
        provenance:'saved_runtime_episode_receipt',spoken_receipt_retained:!!spoken,
        receiver_receipt_retained:!!received,receiver:compact(received,day)});
    }
    evidence.sort((a,b)=>a.us-b.us);
    const exact=evidence.filter(row=>row.exact_own_ref);
    return {first_exact_own_ref_use:exact[0]??null,
      first_successful_exact_own_ref_use:exact.find(row=>row.understood)??null,
      first_successful_ordinary_exact_own_ref_use:exact.find(row=>row.understood&&row.origin==='ordinary')??null,
      same_word_spoken_without_retained_ref:evidence.filter(row=>!row.exact_own_ref).map(row=>
        ({source:row.source,us:row.us,day:row.day,origin:row.origin,text:row.text,peer:row.peer,understood:row.understood})),
      runtime_receipts_rejected:rejected};
  }
  const episodeByFailure=new Map(episodes.map(episode=>[stable([episode.actor,episode.source]),episode]));
  const failures=rows.channel.filter(row=>row.event==='unexpressed'||
    row.event==='received'&&['unknown','unresolved'].includes(row.status));
  const chains=failures.map(failure=>{
    const learner=failure.actor,question='negotiation-question:'+failure.source+':'+learner;
    const originalSpeaker=failure.event==='received'?
      savedChannelIndex.get(stable([failure.peer,'spoken',failure.source,learner])):null;
    const lesson='negotiation-lesson:'+question,episode=episodeByFailure.get(stable([learner,failure.source]));
    const repair=rows.repair.filter(row=>row.reaction?.id===question||row.reaction===question||
      row.source===question||row.source==='teaching-choice:'+question||row.source===lesson);
    const observation=rows.observation.filter(row=>row.actor===learner&&row.source===lesson);
    const learned=observation.find(row=>row.event==='learned');
    const runtimeLearned=episode?.learned_ref&&episode?.learned_word&&Number.isSafeInteger(episode?.learned_us)?
      {actor:learner,source:episode.lesson_source??lesson,us:episode.learned_us,ref:episode.learned_ref,text:episode.learned_word}:null;
    if(learned&&runtimeLearned){assert.equal(learned.ref,runtimeLearned.ref);assert.equal(learned.text,runtimeLearned.text);}
    const learning=learned??runtimeLearned;
    return {origin:episode?.origin??origin(failure.source),learner,teacher:failure.peer,
      source:failure.source,day:day(failure.us),original:compact(failure,day),
      original_speaker_receipt:compact(originalSpeaker,day),
      observer_source_intent:failure.intent??originalSpeaker?.intent??null,
      facial_episode_id:episode?.id??null,question_source:question,lesson_source:lesson,
      repair:repair.map(row=>compact(row,day)),observational_outcomes:observation.map(row=>compact(row,day)),
      learning:compact(learning,day),reuse:learning?futureUse(learning,failure.source,
        [episode?.first_fresh_use,episode?.first_successful_use]):null};
  });
  const chainByFailure=new Map(chains.map(chain=>[stable([chain.learner,chain.source]),chain]));
  const facialEpisodes=episodes.map(episode=>{
    const chain=chainByFailure.get(stable([episode.actor,episode.source]));
    const learned=episode.learned_ref&&episode.learned_word&&Number.isSafeInteger(episode.learned_us)?
      {actor:episode.actor,source:episode.lesson_source,us:episode.learned_us,ref:episode.learned_ref,text:episode.learned_word}:
      chain?.learning??null;
    const reuse=chain?.reuse??(learned?futureUse(learned,episode.source,
      [episode.first_fresh_use,episode.first_successful_use]):null);
    const stages={held:true,
      noticed:Object.hasOwn(episode,'noticed_us')?episode.noticed_us!==null:null,
      inspecting:(episode.counts?.inspecting??0)>0,
      confirmed:episode.question_source!=null||(episode.counts?.questioned??0)>0,
      teaching_selected:(episode.counts?.teaching_selected??0)>0,
      demonstrated:Object.hasOwn(episode,'demonstrated_us')?episode.demonstrated_us!==null:null,
      learned:!!learned};
    return {...episode,origin:episode.origin??origin(episode.source),
      day:Number.isSafeInteger(episode.created_us)?day(episode.created_us):null,
      learned_day:learned?day(learned.us):null,original_receipt_retained:!!chain,
      original:chain?.original??null,learning:compact(learned,day),stages,reuse};
  });
  const coverage=[],daily=[];
  for(const actor of actors){
    for(const name of ['channel','repair','observation','face']){
      const ownerRows=rows[name].filter(row=>row.actor===actor),finalStore=store(result,actor,name);
      const summaryStore=result.facial_communication_repair?.actors?.[actor];
      const counters=finalStore?.counts??finalStore?.counters??
        (name==='face'?summaryStore?.facial_counts:name==='repair'?summaryStore?.repair_counts:null)??null;
      const events=[...new Set([...Object.keys(counters??{}),...ownerRows.map(row=>row.event)])].sort();
      coverage.push({actor,scope:name,...{events:counterCoverage(counters,ownerRows,events)}});
    }
    let previous=null;
    for(const [index,snapshot]of result.daily.entries()){
      const current=channel(snapshot,actor)?.counts??null;
      const delta=current===null?null:Object.fromEntries(Object.entries(current).map(([event,amount])=>{
        const difference=amount-(previous?.[event]??0);if(difference<0)throw Error('channel counters decreased');
        return [event,difference];
      }));
      const receipts=rows.channel.filter(row=>row.actor===actor&&day(row.us)===index+1);
      daily.push({day:index+1,actor,channel_counter_delta:delta,
        channel_saved:tally(receipts,row=>`${origin(row.source)}/${row.event}/${row.status??'<missing>'}`),
        channel_coverage:counterCoverage(delta,receipts,[...new Set([...Object.keys(delta??{}),...receipts.map(row=>row.event)])]),
        facial_cumulative_counts:snapshot.facial_communication_repair?.actors?.[actor]?.counts??null,
        facial_episodes_saved:snapshot.facial_communication_repair?.actors?.[actor]?.episodes?.length??null});
      previous=current;
    }
  }
  const facialFinal=result.facial_communication_repair??null;
  const facialCoverage=actors.map(actor=>{
    const summary=facialFinal?.actors?.[actor],saved=facialEpisodes.filter(row=>row.actor===actor).length;
    const expected=summary?.counts?.episodes??summary?.counts?.started??summary?.counts?.face_held??null;
    return {actor,present:!!summary,cumulative_counts:summary?.counts??null,
      episodes_saved:saved,episodes_expected:expected,
      episodes_missing:expected===null?null:Math.max(0,expected-saved),
      episodes_complete:expected===null?null:expected===saved};
  });
  const tradeRows=new Map();
  for(const snapshot of [...result.daily,result])for(const row of snapshot.portable_items?.records??[]){
    if(row.status==='exchanged')tradeRows.set(stable([row.id,row.us,row.status]),row);
  }
  const tradeCounts=result.portable_items?.counts??null;
  const learningChains=chains.filter(chain=>chain.learning);
  const summary={days:result.daily.length,
    facial_requested:input.scene?.facial_communication_repair??false,
    facial_snapshot_present:facialFinal!==null,facial_enabled:facialFinal?.enabled??false,
    channel:tally(rows.channel,row=>`${origin(row.source)}/${row.event}/${row.status??'<missing>'}`),
    original_failures:tally(chains,chain=>`${chain.origin}/${chain.original.event}/${chain.original.status}`),
    original_failures_by_intent:tally(chains,chain=>`${chain.origin}/${chain.observer_source_intent??'<unknown>'}`),
    facial_episodes:facialEpisodes.length,facial_outcomes:tally(facialEpisodes,row=>`${row.origin}/${row.status??'<missing>'}`),
    facial_episode_stages:Object.fromEntries(['held','noticed','inspecting','confirmed','teaching_selected','demonstrated','learned']
      .map(stage=>[stage,tally(facialEpisodes,row=>row.stages[stage]===null?'unknown':row.stages[stage]?'yes':'no')])),
    facial_learning_episodes:facialEpisodes.filter(row=>row.stages.learned).length,
    facial_successful_fresh_own_ref_reuse:facialEpisodes.filter(row=>row.reuse?.first_successful_exact_own_ref_use).length,
    facial_successful_ordinary_own_ref_reuse:facialEpisodes.filter(row=>row.reuse?.first_successful_ordinary_exact_own_ref_use).length,
    learned_failure_chains:tally(learningChains,row=>row.origin),
    learned_chain_successful_ordinary_own_ref_reuse:tally(learningChains.filter(row=>row.reuse?.first_successful_ordinary_exact_own_ref_use),row=>row.origin),
    saved_observational_outcomes:tally(rows.observation,row=>`${origin(row.source)}/${row.event}`),
    repair_record_events:tally(rows.repair,row=>`${origin(row.source??row.reaction?.id??row.reaction)}/${row.event}`),
    receipts_outside_saved_day_indices:rows.channel.filter(row=>day(row.us)>result.daily.length).length,
    known_missing_channel_records:coverage.filter(row=>row.scope==='channel').reduce((total,row)=>total+
      Object.values(row.events).reduce((sum,event)=>sum+(event.missing_records??0),0),0)};
  return {schema:'facial-communication-analysis-v1',run_root:runRoot,day_us:dayUs,
    ended_us:result.ended_us??null,requested_days:input.config?.days??null,actors,summary,
    daily,coverage,facial_coverage:facialCoverage,snapshot_sizes:snapshotSizes,
    facial_episodes:facialEpisodes,failure_chains:chains,
    trade:{cumulative_counts:tradeCounts,saved_unique_exchanges:tradeRows.size,
      exchange_records_complete:tradeCounts===null?null:tradeRows.size===(tradeCounts.exchanged??0),
      saved_exchanges_by_day:tally([...tradeRows.values()],row=>day(row.us)),
      learning_to_transfer_link:'not_inferred'},
    notes:[
      'Daily/final receipt copies are deduplicated; cumulative counters are never summed across snapshots.',
      'Canonical event day is floor(us / input.clock.day_us) + 1. Snapshot day is its saved daily-array ordinal; no modulo-day timestamp is substituted.',
      'Ordinary and classroom scopes use explicit source prefixes or saved episode origin. Unrecognized sources stay unclassified.',
      'Face appearance, noticing, clarification, demonstration, observed learning, and later own use are separate evidence. Original failed receipts are unchanged.',
      'Success requires a new source after learning, the learner own exact word/ref, and a recorded understanding outcome. Same word alone or a classroom attendance count is insufficient.',
      'A compact runtime use receipt can survive bounded detailed buffers; its provenance and retained receiver receipt are stated separately.',
      'Missing records or missing counters are incomplete/unknown coverage, never proof of inactivity. Symbol usage has no cumulative count here.',
      'A lesson and later ordinary use can share a word/ref without proving that the lesson alone caused that use. Later ordinary uses remain separate negotiations.',
      'Actual world transfer receipts are counted separately; understanding, clarification and teaching do not imply consent or completed transfer.'
    ]};
}
function analyzeRun(root){
  const absolute=path.resolve(root);
  return analyzeData(read(path.join(absolute,'input.json')),read(path.join(absolute,'run','result.json')),absolute);
}
function selfTest(){
  const input={clock:{day_us:100},config:{days:2},scene:{experimental_actor_ids:['a','b']}};
  const failure={event:'received',source:'negotiation:first',us:10,peer:'b',status:'unknown',text:'word'};
  const learned={event:'learned',source:'negotiation-lesson:negotiation-question:negotiation:first:a',us:20,peer:'b',text:'word',ref:'a:own:ref'};
  const spoken={event:'spoken',source:'negotiation:second',us:110,peer:'b',status:'understood',text:'word',intent:'accept'};
  const received={event:'received',source:spoken.source,us:110,peer:'a',status:'interpreted',text:'word',interpreted_concept:'accept',interpreted_ref:'b:own:ref'};
  const symbol={event:'name_used',source:spoken.source,us:110,role:'spoken',word:'word',ref:'a:own:ref'};
  function snapshot(records,counts,other,uses=[]){return {incidental_items:{a:{negotiation_language:{records,counts,
    observational_learning:{records:[learned],counts:{learned:1}}},alphabet_language:{symbol_mb:{memory:{records:uses}}}},
    b:{negotiation_language:{records:other,counts:{received:other.length}}}}};}
  const first=snapshot([failure],{received:1,spoken:0},[]),last=snapshot([failure,spoken],{received:1,spoken:1},[received],[symbol]);
  const result={...last,daily:[first,last],ended_us:200};
  let report=analyzeData(input,result);
  assert.equal(report.failure_chains.length,1);assert.equal(report.summary.channel['ordinary/spoken/understood'],1);
  assert.equal(report.failure_chains[0].reuse.first_successful_ordinary_exact_own_ref_use.day,2);
  assert.equal(report.summary.known_missing_channel_records,0);
  assert.equal(origin('negotiation-lesson:negotiation-question:initial-teaching-runtime:1:accept:prompt:a'),'classroom');
  assert.equal(origin('unrecognized:thing'),'unclassified');
  const missing=structuredClone(result);missing.incidental_items.a.negotiation_language.counts.spoken=4;
  assert.equal(analyzeData(input,missing).summary.known_missing_channel_records,3);
  const noRef=structuredClone(result);for(const snap of [...noRef.daily,noRef])snap.incidental_items.a.alphabet_language.symbol_mb.memory.records=[];
  assert.equal(analyzeData(input,noRef).failure_chains[0].reuse.first_successful_exact_own_ref_use,null);
  const original=structuredClone(noRef);original.facial_communication_repair={enabled:true,actors:{a:{counts:{episodes:1},episodes:[{
    id:'face:1',source:failure.source,origin:'ordinary',created_us:10,peer:'b',form:'meaning_question',status:'learned',
    learned_ref:learned.ref,learned_word:learned.text,learned_us:20,lesson_source:learned.source,
    first_successful_use:{source:failure.source,us:21,text:'word',ref:learned.ref,understood:true}}]}}};
  assert.equal(analyzeData(input,original).summary.facial_successful_fresh_own_ref_reuse,0);
  original.facial_communication_repair.actors.a.episodes[0].first_successful_use={source:spoken.source,us:110,text:'word',ref:learned.ref,understood:true};
  assert.equal(analyzeData(input,original).summary.facial_successful_fresh_own_ref_reuse,1);
  const duplicate=JSON.parse(JSON.stringify(result));duplicate.incidental_items.a.negotiation_language.records[0].status='interpreted';
  assert.throws(()=>analyzeData(input,duplicate),/conflicting channel receipt/);
  console.log('facial analysis self-test passed: dedup, day, source scope, coverage, exact ref, fresh use, conflicting receipts');
}
if(require.main===module){
  const args=process.argv.slice(2);
  if(args.length===1&&args[0]==='--self-test')selfTest();
  else{
    if(args.length<2||args.length>3)throw Error('usage: node facial_communication_analyze.cjs RUN_ROOT OUTPUT_JSON [BASELINE_ROOT]');
    const report=analyzeRun(args[0]);
    if(args[2]){const baseline=analyzeRun(args[2]);report.baseline={run_root:baseline.run_root,summary:baseline.summary,
      coverage:baseline.coverage,facial_coverage:baseline.facial_coverage,trade:baseline.trade,
      interpretation:'Single-seed fresh-run comparison includes changed behavior; no isolated causal estimate.'};}
    const destination=path.resolve(args[1]);if(fs.existsSync(destination))throw Error('refusing to overwrite '+destination);
    fs.mkdirSync(path.dirname(destination),{recursive:true});fs.writeFileSync(destination,JSON.stringify(report,null,2),{flag:'wx'});
    console.log(JSON.stringify({output:destination,summary:report.summary,baseline:report.baseline?.summary??null},null,2));
  }
}
module.exports={analyzeData,analyzeRun,origin,selfTest};
