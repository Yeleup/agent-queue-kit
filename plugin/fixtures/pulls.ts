// The pull requests of GitHub as gh answers them for the merge of a task (plugin/deliver.ts, plugin/deliver.test.ts),
// over a real git bench (plugin/fixtures/repo.ts): a PR's head is the branch on the bench's bare origin, and its merge
// is a real merge commit there (`git merge-tree --write-tree`, `git commit-tree`, `git update-ref` — what GitHub does on
// «Create a merge commit»), refused when the head moved past `--match-head-commit` or the merge conflicts. A merged PR
// whose body says `Closes #N` closes issue N of the fake GitHub (plugin/fixtures/github.ts), unless `closes` is off.
// Every other gh call goes to that fake GitHub, every git call to the real git of the bench. The numbers and texts
// are invented. Orca never loads this file: no entry of orca-plugin.json imports it.
import type { FakeGitHub } from './github.ts'
import type { RunResult, Sys } from '../sys.ts'

export type FakePr = {
  number: number
  url: string
  title: string
  head: string
  base: string
  state: 'OPEN' | 'MERGED' | 'CLOSED'
  isDraft: boolean
  body: string
  /** The head when it was merged; the branch on origin while it is open. */
  mergedHead: string | null
  mergeCommit: string | null
}

export type Pulls = {
  sys: Sys
  prs: FakePr[]
  /** A merged PR closes the issues its body names with `Closes #N`. */
  closes: boolean
  /** The next `gh pr merge` fails with this, once. */
  mergeError: string | null
  /** Runs before a merge (a test moves the base or the branch under it). */
  beforeMerge: (() => Promise<void>) | null
}

const ok = (stdout: string): RunResult => ({ code: 0, stdout, stderr: '' })
const fail = (stderr: string): RunResult => ({ code: 1, stdout: '', stderr })

export function withPulls(gh: FakeGitHub, real: Sys, origin: string): Pulls {
  let next = 100
  const pulls: Pulls = { sys: null as unknown as Sys, prs: [], closes: true, mergeError: null, beforeMerge: null }
  const git = async (...args: string[]) => {
    const r = await real.run('git', args, { cwd: origin })
    return r.code === 0 ? r.stdout.trim() : null
  }
  const value = (args: readonly string[], flag: string) => (args.includes(flag) ? args[args.indexOf(flag) + 1] : undefined)
  const find = (n: string | undefined) => pulls.prs.find((p) => p.number === Number(n))
  const headOf = async (pr: FakePr) => (pr.state === 'MERGED' ? pr.mergedHead : await git('rev-parse', '--verify', '-q', `refs/heads/${pr.head}`))

  const pr = async (args: readonly string[]): Promise<RunResult> => {
    gh.calls.push([...args])
    const verb = args[1]
    if (verb === 'list') {
      const head = value(args, '--head')
      const state = value(args, '--state') ?? 'open'
      const list = pulls.prs.filter((p) => p.head === head && (state === 'all' || p.state.toLowerCase() === state))
      return ok(JSON.stringify(list.map((p) => ({ number: p.number, url: p.url, isDraft: p.isDraft, baseRefName: p.base, state: p.state }))))
    }
    if (verb === 'create') {
      const head = value(args, '--head') as string
      if (pulls.prs.some((p) => p.head === head && p.state === 'OPEN')) return fail(`a pull request for branch "${head}" already exists`)
      if ((await git('rev-parse', '--verify', '-q', `refs/heads/${head}`)) === null) return fail(`No commits between ${value(args, '--base')} and ${head}`)
      const number = ++next
      const body = (await real.readText(value(args, '--body-file') as string)) ?? ''
      pulls.prs.push({
        number,
        url: `https://github.com/acme/my-shop/pull/${number}`,
        title: value(args, '--title') ?? '',
        head,
        base: value(args, '--base') as string,
        state: 'OPEN',
        isDraft: args.includes('--draft'),
        body,
        mergedHead: null,
        mergeCommit: null
      })
      return ok(`https://github.com/acme/my-shop/pull/${number}\n`)
    }
    const p = find(args[2])
    if (!p) return fail(`GraphQL: Could not resolve to a PullRequest with the number of ${args[2]}.`)
    if (verb === 'edit') {
      p.body = (await real.readText(value(args, '--body-file') as string)) ?? ''
      return ok(`${p.url}\n`)
    }
    if (verb === 'ready') {
      p.isDraft = false
      return ok('')
    }
    if (verb === 'view') {
      return ok(
        JSON.stringify({
          number: p.number,
          url: p.url,
          state: p.state,
          headRefOid: await headOf(p),
          baseRefName: p.base,
          mergeCommit: p.mergeCommit ? { oid: p.mergeCommit } : null
        })
      )
    }
    if (verb === 'merge') {
      if (pulls.beforeMerge) {
        const before = pulls.beforeMerge
        pulls.beforeMerge = null
        await before()
      }
      if (pulls.mergeError) {
        const e = pulls.mergeError
        pulls.mergeError = null
        return fail(e)
      }
      if (p.state !== 'OPEN') return fail(`Pull request #${p.number} is not open`)
      if (p.isDraft) return fail(`Pull request #${p.number} is still a draft`)
      const head = await headOf(p)
      const match = value(args, '--match-head-commit')
      if (match && head !== match) return fail('GraphQL: Head branch was modified. Review and try the merge again. (mergePullRequest)')
      const tree = await real.run('git', ['merge-tree', '--write-tree', `refs/heads/${p.base}`, head as string], { cwd: origin })
      if (tree.code !== 0) return fail('GraphQL: Pull Request is not mergeable (mergePullRequest)')
      const base = await git('rev-parse', `refs/heads/${p.base}`)
      const commit = await git('commit-tree', tree.stdout.split('\n')[0].trim(), '-p', base as string, '-p', head as string, '-m', `Merge pull request #${p.number}`)
      if (commit === null || (await git('update-ref', `refs/heads/${p.base}`, commit, base as string)) === null) return fail('merge failed')
      Object.assign(p, { state: 'MERGED', mergedHead: head, mergeCommit: commit })
      if (pulls.closes) for (const m of p.body.matchAll(/Closes #([0-9]+)/g)) gh.closed.add(Number(m[1]))
      return ok('')
    }
    return fail(`fake gh: unexpected pr ${args.join(' ')}`)
  }

  pulls.sys = {
    platform: real.platform,
    readText: real.readText,
    writeText: real.writeText,
    move: real.move,
    which: real.which,
    async run(file, args, options) {
      if (file === 'git') return real.run(file, args, options)
      if (file === 'gh' && args[0] === 'pr') return pr(args)
      if (file === 'gh' && args[0] === 'issue' && args[1] === 'close') {
        const number = Number(args[2])
        const comment = value(args, '--comment')
        if (comment) await gh.sys.run('gh', ['issue', 'comment', String(number), '--repo', value(args, '--repo') ?? '', '--body', comment], options)
        gh.calls.push([...args])
        gh.closed.add(number)
        return ok('')
      }
      return gh.sys.run(file, args, options)
    }
  }
  return pulls
}
