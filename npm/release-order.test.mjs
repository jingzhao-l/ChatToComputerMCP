import test from 'node:test';
import assert from 'node:assert/strict';
import {requireNewStableVersion,requireUnusedVersion,requirePublishedCommit} from '../tests/check_release_order.mjs';
test('stable publication advances latest without version reuse or downgrade',()=>{
  assert.equal(requireNewStableVersion('0.10.0','"0.9.9"'),'0.9.9');
  assert.equal(requireNewStableVersion('1.0.0','["0.99.9"]'),'0.99.9');
  assert.throws(()=>requireNewStableVersion('0.6.1','"0.6.1"'),/does not advance/);
  assert.throws(()=>requireNewStableVersion('0.6.1','"0.6.2"'),/does not advance/);
  assert.throws(()=>requireNewStableVersion('0.6.2-rc.1','"0.6.1"'),/Invalid/);
  assert.throws(()=>requireNewStableVersion('0.6.2','["0.6.1","0.6.0"]'),/not a valid/);
  assert.throws(()=>requireNewStableVersion('0.6.2','{"error":"network"}'),/not a valid/);
});

test('immutable version preflight requires a successful registry versions list',()=>{
  requireUnusedVersion('0.7.3','["0.0.0-stage","0.7.2"]');
  for (const invalid of ['[]','null','{}','"0.7.2"','["0.7.2",null]','not json'])
    assert.throws(()=>requireUnusedVersion('0.7.3',invalid));
  assert.throws(()=>requireUnusedVersion('0.7.3','["0.7.2","0.7.3"]'),/already exists/);
});
test('registry read-back binds exact version and commit, integrity metadata and latest',()=>{
  const commit='a'.repeat(40);
  const info={version:'0.7.3',gitHead:commit,'dist.integrity':'sha512-'+'A'.repeat(86)+'=='};
  const verify=(data,latest='"0.7.3"')=>requirePublishedCommit('0.7.3',commit,JSON.stringify(data),latest);
  verify(info); verify([info],'["0.7.3"]');
  for (const invalid of [null,[],[info,info],{...info,version:'0.7.2'},
      {...info,gitHead:'b'.repeat(40)},{...info,'dist.integrity':'sha512-bad'}])
    assert.throws(()=>verify(invalid));
  assert.throws(()=>verify(info,'"0.7.2"'),/latest/);
  assert.throws(()=>verify(info,'"0.7.4"'),/latest/);
  assert.throws(()=>verify(info,'{}'));
});
