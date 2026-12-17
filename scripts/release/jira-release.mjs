#!/usr/bin/env node
/*
 * See the NOTICE file distributed with this work for additional
 * information regarding copyright ownership.
 *
 * This is free software; you can redistribute it and/or modify it
 * under the terms of the GNU Lesser General Public License as
 * published by the Free Software Foundation; either version 2.1 of
 * the License, or (at your option) any later version.
 *
 * This software is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU
 * Lesser General Public License for more details.
 *
 * You should have received a copy of the GNU Lesser General Public
 * License along with this software; if not, write to the Free
 * Software Foundation, Inc., 51 Franklin St, Fifth Floor, Boston, MA
 * 02110-1301 USA, or see the FSF site: http://www.fsf.org.
 */

// Computes the release type and the release notes of semantic-release from the JIRA issues of the commits, since the
// commits follow the XWiki convention "<JIRA key>: <JIRA issue title>" instead of the Conventional Commits.
// Called by @semantic-release/exec (see .releaserc.json):
//   jira-release.mjs analyze <from>            prints major, minor, patch, or nothing when no release is needed
//   jira-release.mjs notes <from> <version>    prints the release notes (Markdown)
// <from> is the commit of the previous release (all the history when empty).
//
// Rules:
// - a commit whose subject starts with "[release]" or "[Misc]" does not trigger a release and is not in the notes;
// - a "BREAKING CHANGE:" footer in a commit, or the "breaking" label on one of its issues -> major;
// - a New Feature issue -> minor, any other issue type -> patch;
// - a commit without an issue key (other than the above) is reported on stderr and ignored.
//
// Environment: JIRA_URL (default https://jira.xwiki.org), JIRA_PROJECT (default HELM), JIRA_API_TOKEN (optional, the
// project is publicly readable).

import { execFileSync } from 'node:child_process';

const JIRA_URL = (process.env.JIRA_URL || 'https://jira.xwiki.org').replace(/\/$/, '');
const JIRA_PROJECT = process.env.JIRA_PROJECT || 'HELM';
const KEY_PATTERN = new RegExp(`\\b${JIRA_PROJECT}-\\d+\\b`, 'g');
const IGNORED_SUBJECT = /^\[(release|misc)\]/i;
const BREAKING_FOOTER = /^BREAKING[ -]CHANGE:\s*(.+)$/m;
const BREAKING_LABEL = 'breaking';
// Sections of the notes, in the order of the previous release notes of the project
const SECTIONS = [['Bug', 'Bugs'], ['Improvement', 'Improvements'], ['New Feature', 'New Features']];

function readCommits(from) {
  const range = from ? [`${from}..HEAD`] : ['HEAD'];
  // Records separated by \x1e, fields by \x1f
  const log = execFileSync('git', ['log', '--no-merges', '--format=%H%x1f%B%x1e', ...range], { encoding: 'utf8' });
  return log.split('\x1e').map((record) => record.trim()).filter(Boolean).map((record) => {
    const [hash, message] = record.split('\x1f');
    const subject = message.split('\n', 1)[0].trim();
    const breaking = message.match(BREAKING_FOOTER);
    return {
      hash,
      subject,
      keys: [...new Set(subject.match(KEY_PATTERN) || [])],
      breaking: breaking ? breaking[1].trim() : null
    };
  }).filter((commit) => {
    if (IGNORED_SUBJECT.test(commit.subject)) {
      return false;
    }
    if (commit.keys.length === 0) {
      console.error(`Ignoring commit ${commit.hash.substring(0, 7)} without ${JIRA_PROJECT} issue: ${commit.subject}`);
      return false;
    }
    return true;
  });
}

async function fetchIssue(key) {
  const headers = { Accept: 'application/json' };
  if (process.env.JIRA_API_TOKEN) {
    headers.Authorization = `Bearer ${process.env.JIRA_API_TOKEN}`;
  }
  const response = await fetch(`${JIRA_URL}/rest/api/2/issue/${key}?fields=summary,issuetype,labels`, { headers });
  const contentType = response.headers.get('content-type') || '';
  if (!response.ok || !contentType.includes('application/json')) {
    // Failing is better than releasing with a wrong version or incomplete notes
    throw new Error(`Failed to read ${key} from ${JIRA_URL}: HTTP ${response.status}, ${contentType}`);
  }
  const { fields } = await response.json();
  return { key, summary: fields.summary, type: fields.issuetype.name, labels: fields.labels || [] };
}

async function readIssues(commits) {
  const keys = [...new Set(commits.flatMap((commit) => commit.keys))];
  return new Map(await Promise.all(keys.map(async (key) => [key, await fetchIssue(key)])));
}

function releaseType(commits, issues) {
  const types = commits.flatMap((commit) => [
    commit.breaking ? 'major' : null,
    ...commit.keys.map((key) => {
      const issue = issues.get(key);
      if (issue.labels.includes(BREAKING_LABEL)) {
        return 'major';
      }
      return issue.type === 'New Feature' ? 'minor' : 'patch';
    })
  ]);
  return ['major', 'minor', 'patch'].find((type) => types.includes(type)) || '';
}

function releaseNotes(commits, issues, version) {
  const browse = (key) => `[${key}](${JIRA_URL}/browse/${key})`;
  const lines = [`## xwiki-helm ${version}`, ''];

  const breaking = commits.filter((commit) => commit.breaking);
  const breakingLabels = [...issues.values()].filter((issue) => issue.labels.includes(BREAKING_LABEL));
  if (breaking.length > 0 || breakingLabels.length > 0) {
    lines.push('### Breaking changes', '');
    breaking.forEach((commit) => lines.push(`* ${commit.keys.map(browse).join(', ')}: ${commit.breaking}`));
    breakingLabels.filter((issue) => !breaking.some((commit) => commit.keys.includes(issue.key)))
      .forEach((issue) => lines.push(`* ${browse(issue.key)}: ${issue.summary}`));
    lines.push('');
  }

  const sorted = [...issues.values()].sort((a, b) => Number(a.key.split('-')[1]) - Number(b.key.split('-')[1]));
  const known = SECTIONS.map(([type]) => type);
  const sections = [...SECTIONS, ...[...new Set(sorted.map((issue) => issue.type))]
    .filter((type) => !known.includes(type)).map((type) => [type, `${type}s`])];
  for (const [type, title] of sections) {
    const sectionIssues = sorted.filter((issue) => issue.type === type);
    if (sectionIssues.length > 0) {
      lines.push(`### ${title}`, '', ...sectionIssues.map((issue) => `* ${browse(issue.key)}: ${issue.summary}`), '');
    }
  }
  return lines.join('\n');
}

async function main() {
  const [command, from = '', version = ''] = process.argv.slice(2);
  if (!['analyze', 'notes'].includes(command)) {
    throw new Error('Usage: jira-release.mjs analyze <from> | notes <from> <version>');
  }
  const commits = readCommits(from);
  const issues = await readIssues(commits);
  process.stdout.write(command === 'analyze' ? releaseType(commits, issues) : releaseNotes(commits, issues, version));
}

main().catch((error) => {
  console.error(error.message);
  process.exit(1);
});
