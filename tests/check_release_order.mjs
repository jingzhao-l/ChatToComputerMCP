/* SPDX-License-Identifier: Apache-2.0 */
import fs from 'node:fs';
import {fileURLToPath} from 'node:url';
import path from 'node:path';
import {compareVersions,parseRegistryLatest,validVersion} from '../bin/update-support.mjs';

export function requireNewStableVersion(candidate, registryOutput) {
  if (!validVersion(candidate)) throw Error('Invalid release version');
  const latest = parseRegistryLatest(registryOutput);
  if (compareVersions(candidate, latest) <= 0)
    throw Error('Stable release '+candidate+' does not advance npm latest '+latest);
  return latest;
}
// A failed exact-version lookup is not evidence that a version is unused.
export function requireUnusedVersion(candidate, registryOutput) {
  if (!validVersion(candidate)) throw Error('Invalid release version');
  const versions = JSON.parse(registryOutput);
  if (!Array.isArray(versions) || !versions.length ||
      versions.some(v => typeof v !== 'string' || !v.length))
    throw Error('Invalid registry versions list');
  if (versions.includes(candidate)) throw Error('Version already exists on npm');
}
export function requirePublishedCommit(version, commit, registryOutput, latestOutput) {
  if (!validVersion(version) || !/^[a-f0-9]{40}$/.test(commit))
    throw Error('Invalid publication identity');
  let info = JSON.parse(registryOutput);
  if (Array.isArray(info) && info.length === 1) info = info[0];
  if (!info || info.version !== version || info.gitHead !== commit ||
      typeof info['dist.integrity'] !== 'string' ||
      !/^sha512-[A-Za-z0-9+/]{86}==$/.test(info['dist.integrity']))
    throw Error('Registry metadata does not match release commit');
  if (parseRegistryLatest(latestOutput) !== version)
    throw Error('Registry latest does not match release');
}
if (process.argv[1] && path.resolve(process.argv[1])===fileURLToPath(import.meta.url)) {
  const version=JSON.parse(fs.readFileSync(new URL('../package.json',import.meta.url),'utf8')).version;
  if (process.argv[2] === '--unused') {
    requireUnusedVersion(version,fs.readFileSync(process.argv[3],'utf8'));
    console.log('Verified unused version '+version);
  } else if (process.argv[2] === '--published') {
    requirePublishedCommit(version,process.argv[3],fs.readFileSync(process.argv[4],'utf8'),
      fs.readFileSync(process.argv[5],'utf8'));
    console.log('Verified registry version, commit, integrity metadata and latest: '+version);
  } else {
    const latest=requireNewStableVersion(version,fs.readFileSync(process.argv[2],'utf8'));
    console.log('Verified stable release '+version+' advances '+latest);
  }
}
