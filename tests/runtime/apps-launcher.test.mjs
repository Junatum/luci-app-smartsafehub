// SPDX-License-Identifier: GPL-3.0-or-later
import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {normalizeState, selectApps, recordRecent} from '../../root/usr/lib/smartsafehub/launcher/launcher.mjs';
const apps=[{id:'retro-arcade',name:'Retro Arcade',description:'Classic games',category:'entertainment',index:0},{id:'image-studio',name:'Image Studio',description:'Edit photos',category:'utilities',index:1},{id:'sudoku',name:'Sudoku',description:'Number puzzle',category:'entertainment',index:2}];
const ids=apps.map(a=>a.id);
const initial=()=>normalizeState(null,ids,'en');
test('stored preferences are typed, bounded, de-duplicated and pruned to installed apps',()=>{
  assert.deepEqual(normalizeState({language:'constructor',theme:'javascript:',sort:'bad',favorites:['sudoku','sudoku','missing',3],recent:['retro-arcade','../admin','image-studio']},ids,'ja'),{language:'ja',theme:null,sort:'default',favorites:['sudoku'],recent:['retro-arcade','image-studio']});
  assert.deepEqual(normalizeState({language:'en',theme:'dark',sort:'favorite'},ids),{language:'en',theme:'dark',sort:'favorite',favorites:[],recent:[]});
});
test('search matches name, description, id and translated category; filters combine with search',()=>{
  const s=initial();
  assert.deepEqual(selectApps(apps,s,'all',' EDIT ').map(a=>a.id),['image-studio']);
  assert.deepEqual(selectApps(apps,s,'entertainment','edit'),[]);
  assert.deepEqual(selectApps(apps,s,'all','games').map(a=>a.id),['retro-arcade','sudoku']);
  assert.deepEqual(selectApps(apps,s,'all','retro-arcade').map(a=>a.id),['retro-arcade']);
  assert.deepEqual(selectApps(apps,s,'all','nothing'),[]);
});
test('favorites, recent ordering, name sorting and reset to catalog order',()=>{
  const s=initial();s.favorites=['sudoku'];
  recordRecent(s,'retro-arcade');recordRecent(s,'image-studio');recordRecent(s,'retro-arcade');recordRecent(s,'../admin');
  assert.deepEqual(s.recent,['retro-arcade','image-studio']);
  assert.deepEqual(selectApps(apps,s,'favorite','').map(a=>a.id),['sudoku']);
  assert.deepEqual(selectApps(apps,s,'recent','').map(a=>a.id),['retro-arcade','image-studio']);
  s.sort='name';assert.deepEqual(selectApps(apps,s,'all','').map(a=>a.id),['image-studio','retro-arcade','sudoku']);
  s.sort='favorite';assert.deepEqual(selectApps(apps,s,'all','').map(a=>a.id),['sudoku','retro-arcade','image-studio']);
  s.sort='recent';assert.deepEqual(selectApps(apps,s,'all','').map(a=>a.id),['retro-arcade','image-studio','sudoku']);
  s.sort='default';assert.deepEqual(selectApps(apps,s,'all','').map(a=>a.id),ids);
  assert.deepEqual(apps.map(a=>a.id),ids,'do not mutate the original catalog order');
  for(let i=0;i<30;i++)recordRecent(s,`app-${i}`);
  assert.equal(s.recent.length,20);assert.equal(s.recent[0],'app-29');
});
test('launcher assets use only the LAN CGI, with no remote scripts or network APIs',()=>{
  const asset=name=>readFileSync(new URL(`../../root/usr/lib/smartsafehub/launcher/${name}`,import.meta.url),'utf8');
  const html=asset('page-start.html')+asset('page-end.html');
  assert.ok(html.includes('value="http://apps.smartsafehub.com/"'));
  for(const match of html.matchAll(/(?:src|href)="([^"]+)"/g))assert.match(match[1],/^\/cgi-bin\/smartsafehub-app-launcher\/(?:style\.css|launcher\.mjs|qr\.svg)$/);
  assert.doesNotMatch(asset('launcher.mjs'),/\b(?:fetch|XMLHttpRequest|WebSocket|eval)\s*\(|\.innerHTML\s*=/);
  assert.doesNotMatch(asset('style.css'),/@import|url\s*\(/);
  assert.match(asset('style.css'),/prefers-reduced-motion/);
});

test('installation status combines with categories, search and favorites; recent includes only runnable apps',()=>{
  const catalog=[{...apps[0],status:'uninstalled'},{...apps[1],status:'installed'},{...apps[2],status:'unavailable'}];
  const s=initial();s.favorites=['retro-arcade','sudoku'];s.recent=['retro-arcade','sudoku','image-studio'];
  const ids=(filter='all',query='',status='all')=>selectApps(catalog,s,filter,query,status).map(a=>a.id);
  assert.deepEqual(ids(),['image-studio','retro-arcade','sudoku']);
  assert.deepEqual(ids('all','','installed'),['image-studio','sudoku']);
  assert.deepEqual(ids('all','','uninstalled'),['retro-arcade']);
  assert.deepEqual(ids('entertainment','retro','uninstalled'),['retro-arcade']);
  assert.deepEqual(ids('entertainment','retro','installed'),[]);
  assert.deepEqual(ids('favorite','','uninstalled'),['retro-arcade']);
  assert.deepEqual(ids('recent'),['image-studio']);
  assert.deepEqual(ids('recent','','uninstalled'),[]);
});

test('reviewed management apps share the library filters and recent ordering',()=>{
  const catalog=[...apps,{id:'jarbis',name:'Jarbis',description:'Smart home',category:'smart_home',status:'installed',index:3},{id:'travelmate',name:'Travelmate',description:'Wi-Fi',category:'network',status:'uninstalled',index:4}];
  const state=normalizeState({recent:['jarbis','travelmate'],favorites:['travelmate']},catalog.map(a=>a.id),'en');
  assert.deepEqual(selectApps(catalog,state,'smart_home','','installed').map(a=>a.id),['jarbis']);
  assert.deepEqual(selectApps(catalog,state,'network','travel','uninstalled').map(a=>a.id),['travelmate']);
  assert.deepEqual(selectApps(catalog,state,'favorite','','uninstalled').map(a=>a.id),['travelmate']);
  assert.deepEqual(selectApps(catalog,state,'recent','').map(a=>a.id),['jarbis']);
});
