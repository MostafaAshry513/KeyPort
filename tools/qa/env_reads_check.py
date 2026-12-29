#!/usr/bin/env python3
"""Every environment variable a check reads is mapped where that check runs.

WHY THIS EXISTS
    132 made gate_entry_check.py read a new input - each entry's results artifact, fetched from the run - and nothing
    put the credential that read needs into the job that runs the check. From 499516d the gate reds every entry in 26
    seconds with "no GITHUB_TOKEN or GH_TOKEN here" and dies before it spends an emulator. The self-test could not see
    it: a self-test runs where its author runs it, with that environment, and the gate step runs where the workflow puts
    it. A change to what a check reads is a change to the check's environment, and that is a change to test where the
    check actually runs.

WHAT IT DOES
    Takes every python script a workflow invokes with `python3` - and every script a runner it invokes runs from its own
    CHECKS list, which is the second half of the same question - collects the environment variables that script reads
    without a fallback, and requires each one to be reachable from the step that invokes it: the step's own env, its
    job's env, the workflow's env, or a name written to $GITHUB_ENV by an earlier step of the same job. Anything else is
    a defect naming the variable, the script, the step and the job.

WHAT IT ACCEPTS, AND WHY EACH IS NAMED HERE RATHER THAN INFERRED
    - PROVIDED_BY_ACTIONS: set by the runner for every step, so a workflow has nothing to map. GITHUB_TOKEN is
      deliberately NOT among them: it is not in the environment unless a step maps it, and forgetting that mapping is
      the defect this check exists for.
    - ALTERNATIVES: a script that takes whichever of a group it finds needs one of them mapped, not all of them.
    - DECLARED_OPTIONAL: a read the workflow must NOT satisfy, with the reason written beside it.
    A read with a fallback (`os.environ.get("X", default)`) is not a requirement, and a variable the script assigns
    itself is not one either; both are accepted silently because neither can break a step.

    A RUNNER IS PART OF THE STEP. qa-host.yml invokes host_all.py and nothing else, and host_all.py runs every check in
    its CHECKS list through subprocess. Reading only the workflow's own `python3 ...` tokens therefore read the runner
    and none of the twenty-five checks behind it, so gate_entry_check.py's credential requirement was invisible from the
    workflow that needed to map it: a3f5916 shipped a build arm whose token was never mapped, and Host checks refused
    every entry with "no GITHUB_TOKEN or GH_TOKEN here" in a red that read like five stale hashes. Any script that names
    other checks in a CHECKS list is followed, with no name list to keep in step, and only where the step invokes it
    without `--self-test`: a self-test runs each check's fixtures, and its reads are not the step's.

WHAT IT DOES NOT DO
    It does not follow a script's control flow: a read inside a branch this workflow never takes still counts, which is
    why the two declarations above exist. It does not read shell scripts, whose environment and whose reads are a
    different problem.

WHAT IT WOULD NOT HAVE CAUGHT, AND THE RULE THAT DOES
    Every gate failure in one night lived inside one HTTP call: no token in the step, an artifact name inferred from the
    kind of run instead of read from the run, and an archive redirect that answered 401 because the credential followed
    it. None of those is an environment-mapping problem, so this check is silent on all three and was green on every
    tree that carried them. What catches that class is not a static check: a check that goes and fetches something is
    proved by a run, and only by a run. Read this one as the guard on the mapping, and read every fetching check's
    evidence as "proved against a stub" until a dispatch says otherwise.

USAGE
    tools/qa/env_reads_check.py                lint every .github/workflows/*.yml
    tools/qa/env_reads_check.py FILE...        lint the named workflows
    tools/qa/env_reads_check.py --self-test    prove it reds on each defect it claims to catch

    Exit 0 clean, 1 on any defect, 2 on a self-test failure. Needs PyYAML, like wf_lint.py; without it this check says
    so and exits 1 rather than reporting a clean tree it never read.
"""
import ast
import glob
import os
import re
import sys

try:
    import yaml
except ImportError:  # the tools box has no PyYAML; CI and the workspace box do
    yaml = None

WORKFLOW_GLOB = os.path.join(".github", "workflows", "*.yml")
WORKFLOW_GLOB_YAML = os.path.join(".github", "workflows", "*.yaml")

# Set by the runner for every step. Kept as an explicit list rather than a GITHUB_* prefix, because GITHUB_TOKEN
# matches that prefix and is the one variable that is not there unless a step maps it.
PROVIDED_BY_ACTIONS = frozenset([
    "CI", "HOME", "PATH", "TMPDIR",
    "GITHUB_ACTOR", "GITHUB_API_URL", "GITHUB_BASE_REF", "GITHUB_ENV", "GITHUB_EVENT_NAME", "GITHUB_EVENT_PATH",
    "GITHUB_HEAD_REF", "GITHUB_OUTPUT", "GITHUB_PATH", "GITHUB_REF", "GITHUB_REF_NAME", "GITHUB_REPOSITORY",
    "GITHUB_RUN_ID", "GITHUB_RUN_NUMBER", "GITHUB_SERVER_URL", "GITHUB_SHA", "GITHUB_STEP_SUMMARY", "GITHUB_WORKSPACE",
    "RUNNER_ARCH", "RUNNER_NAME", "RUNNER_OS", "RUNNER_TEMP", "RUNNER_TOOL_CACHE", "RUNNER_WORKSPACE",
])

# One mapping satisfies a read of any member. gate_entry_check.py takes whichever it finds:
# `os.environ.get("GITHUB_TOKEN") or os.environ.get("GH_TOKEN")`.
ALTERNATIVES = (
    ("GITHUB_TOKEN", "GH_TOKEN"),
)

# (script, variable) -> why the workflow must not map it. Every entry is printed when it is relied on.
DECLARED_OPTIONAL = {
    ("palette_chord_check.py", "SABOTAGE"): (
        "a switch that replaces the check with one that finds nothing, so its redcheck can prove the check can go red; "
        "a workflow that set it would turn a real run into a deliberate pass"),
    ("emit_cost_check.py", "SABOTAGE"): (
        "a switch that makes the compare function pass everything, so its redcheck can prove the comparison can go red; "
        "a workflow that set it would turn a real cost check into a deliberate pass. Unmapped on purpose, which is why "
        "the two steps that run it (qa-host.yml's host suite and the full gate's host-checks) are not defects"),
    ("ledger_collect.py", "SABOTAGE"): (
        "a switch for the collector's own redcheck, compared against '1'; a workflow that set it would turn a real "
        "collection run into a deliberate failure"),
    # THE TWO THE GATE ITSELF RUNS, DECLARED RATHER THAN MAPPED. Both are read by checks the full gate invokes in the
    # host-checks step, and neither may be mapped there: KP_PUSHED_RANGE is the range a push is adding, so mapping it
    # would make every gate run judge its entries against a push range that does not exist, and SABOTAGE turns a real
    # check into a deliberate pass. Declaring them is the truthful record of that, not a silencer: a workflow that
    # mapped either one is a defect in the branch above.
    ("entry_fields_check.py", "KP_PUSHED_RANGE"): (
        "the range a push is adding, read as the default of --pushed-range so a member a push announces as moved is "
        "reported STALE rather than FAIL; it is a scope knob for a push, and a gate run that mapped it would judge "
        "every entry against a range no push produced"),
    ("lib_entries_check.py", "SABOTAGE"): (
        "a switch that stops a member's own bytes from moving its entry, so its redcheck can prove that rule can go "
        "red; a workflow that set it would turn a real check into a deliberate pass"),
    ("source_path_check.py", "SABOTAGE"): (
        "a switch that makes every path resolve, so its redcheck can prove the resolution rule can go red; a workflow "
        "that set it would turn a real resolution pass into a deliberate pass, which is why qa-gate.yml's docs step "
        "runs it without one. Found by this check on the tree that added the step: the step runs the check, the check "
        "reads the switch, and nothing declared the read"),
    ("prepush.py", "KP_PREPUSH_SABOTAGE"): (
        "the switch that runs the pre-push pass's own sabotage leg - the same checks with their guards inverted, which "
        "must red - and the push pass sets it for that leg and unsets it for the real one. A gate that mapped it would "
        "run every host check against inverted guards and call the result a verdict; unmapped, the gate runs the real "
        "pass, which is what it is for. Found by this check on the tree that added the host-checks step"),
    ("adb_shape_check.py", "SABOTAGE"): (
        "a switch that makes the shape check find nothing, so its redcheck can prove the check can go red; a workflow "
        "that set it would turn a real shape check into a deliberate pass. It is a subject of the host suite, so the "
        "steps that run host_all.py reach it without ever setting it"),
    ("exec_bit_check.py", "SABOTAGE"): (
        "the switch its own sabotage case sets for the CHILD run it spawns (exec_bit_check.py:81 puts SABOTAGE=1 into the "
        "child's env dict), so the script supplies it rather than reading one a step must map; a workflow that set it "
        "would make every real run the deliberate blind one. Found by this check on qa-host.yml's three steps that run "
        "it - the same shape as the others here, with the switch assigned instead of inherited"),
    ("emitter_guard_check.py", "SABOTAGE"): (
        "a switch that judges an unguarded emitter body as if the sweep had not happened, so its redcheck can prove "
        "the check can go red; a workflow that set it would turn a real emitter-guard run into a deliberate pass. "
        "Found by this check on the tree that added emitter_guard_check.py: the new check reads the switch and the "
        "host-checks step that runs it maps nothing, which is a declaration, not a mapping"),
}


def _literal(node):
    if isinstance(node, ast.Constant) and isinstance(node.value, str):
        return node.value
    return None


def _is_environ(node):
    return isinstance(node, ast.Attribute) and node.attr == "environ"


def _parents(tree):
    par = {}
    for node in ast.walk(tree):
        for child in ast.iter_child_nodes(node):
            par[child] = node
    return par


def _literal_keys(node):
    """True when node is a literal or a tuple/list/set of literals: a set of names, not a computed key."""
    if isinstance(node, ast.Constant) and isinstance(node.value, str):
        return True
    if isinstance(node, (ast.Tuple, ast.List, ast.Set)):
        return bool(node.elts) and all(isinstance(e, ast.Constant) and isinstance(e.value, str) for e in node.elts)
    return False


def _module_string_consts(tree):
    """Name -> the string a module-level assignment gives it: `K = "GITHUB_TOKEN"` at the top of the file.

    A KEY IS NOT COMPUTED BECAUSE IT IS SPELLED WITH A NAME. prepush.py reads `os.environ.get(WALK_BASE_ENV)` and
    WALK_BASE_ENV is one assignment above it holding the literal, so the read is as decidable as the literal is: the
    workflow has to map that name, or not, and this check can say which. Only a bare string constant is resolved - a
    name built by an expression (a concatenation, a format, a dict lookup) stays undecidable, which is what the
    "a computed key" self-test holds on to.
    """
    out = {}
    for node in getattr(tree, "body", []):
        if isinstance(node, ast.Assign) and len(node.targets) == 1 and isinstance(node.targets[0], ast.Name):
            v = _literal(node.value)
            if v is not None:
                out[node.targets[0].id] = v
        elif isinstance(node, ast.AnnAssign) and isinstance(node.target, ast.Name) and node.value is not None:
            v = _literal(node.value)
            if v is not None:
                out[node.target.id] = v
    return out


def _comprehension_keys(name, node, parents):
    """The literal names a comprehension reads through, or None when the iterable is not a literal set.

    apk_check.py reads `[os.environ.get(k) for k in ("ANDROID_SDK_ROOT", "ANDROID_HOME", "ANDROID_SDK")]`: one call
    in the source, three variables at run time, every one of them decided by a literal tuple. A comprehension over a
    computed iterable (`for k in names`) answers None and stays undecidable.
    """
    cur = parents.get(node)
    while cur is not None and not isinstance(cur, (ast.ListComp, ast.SetComp, ast.GeneratorExp, ast.DictComp)):
        cur = parents.get(cur)
    if cur is None:
        return None
    for gen in cur.generators:
        if isinstance(gen.target, ast.Name) and gen.target.id == name and _literal_keys(gen.iter):
            elts = gen.iter.elts if isinstance(gen.iter, (ast.Tuple, ast.List, ast.Set)) else [gen.iter]
            return [e.value for e in elts]
    return None


def _or_fallback(node, parents):
    """True when the read is a non-final arm of an `or`: `os.environ.get("X") or "default"` has its fallback in the
    expression, which is the same tolerance `get("X", "default")` states with an argument.

    Only a non-final arm counts: in `x or os.environ.get("Y")` a missing Y still leaves the whole expression None, so
    that read has no fallback and stays required.
    """
    child, cur = node, parents.get(node)
    while isinstance(cur, ast.BoolOp) and isinstance(cur.op, ast.Or):
        idx = next((i for i, v in enumerate(cur.values) if v is child), None)
        if idx is not None and idx < len(cur.values) - 1:
            return True
        child, cur = cur, parents.get(cur)
    return False


def _subtracts(test, kname):
    """True when this comprehension filter only REMOVES named keys, which is not a read of any of them."""
    if isinstance(test, ast.UnaryOp) and isinstance(test.op, ast.Not):
        # `not k == "X"` removes X, exactly as `k != "X"` does; `not k != "X"` keeps only X, which is a read.
        inner = test.operand
        if isinstance(inner, ast.Compare) and len(inner.ops) == 1 and isinstance(inner.left, ast.Name) \
                and inner.left.id == kname:
            op, right = inner.ops[0], inner.comparators[0]
            if isinstance(op, (ast.Eq, ast.In)):
                return _literal_keys(right)
            return False
        return _subtracts(inner, kname)
    if isinstance(test, ast.BoolOp) and isinstance(test.op, ast.And):
        return all(_subtracts(t, kname) for t in test.values)
    if isinstance(test, ast.Compare) and len(test.ops) == 1 and isinstance(test.left, ast.Name) \
            and test.left.id == kname:
        op, right = test.ops[0], test.comparators[0]
        if isinstance(op, (ast.NotEq, ast.NotIn)):
            return _literal_keys(right)
    return False


def _is_environment_copy(call, parents):
    """True when this items()/keys()/values() call only feeds a copy of the environment.

    A copy that subtracts named keys reads nothing: every key passes through and the named ones are removed, which is
    the opposite of a read. The shape is real, and it is what a self-test uses to hand a child process a clean
    environment - commit_identity_check.py builds one to strip the GIT_* identity variables before committing a fixture.

    A copy that KEEPS keys by name (if k == "GH_TOKEN", if k in ("A", "B")) is a read through a filter, and it stays
    blind: which keys it needs is decided by a comparison that cannot be resolved to one variable.
    """
    gen = parents.get(call)
    if not isinstance(gen, ast.comprehension):
        return False
    comp = parents.get(gen)
    if not isinstance(comp, ast.DictComp):
        return False
    target = gen.target
    if not isinstance(target, ast.Tuple) or len(target.elts) != 2:
        return False
    if not isinstance(comp.key, ast.Name) or not isinstance(target.elts[0], ast.Name) \
            or comp.key.id != target.elts[0].id:
        return False
    return all(_subtracts(t, target.elts[0].id) for t in gen.ifs)


def env_reads(path):
    """(required, optional, blind, resolved) for one python file.

    required maps each variable read without a fallback to the line that reads it; optional holds the ones read with
    one; blind lists the reads whose variable cannot be decided from the source; resolved maps a variable that is not
    required to the reason it is not, in words a workflow's note can print - a default argument, an `or` fallback, or
    a comprehension over a literal set of names.
    """
    try:
        with open(path, encoding="utf-8") as f:
            tree = ast.parse(f.read())
    except (OSError, SyntaxError) as e:
        return None, None, ["cannot be parsed (%s)" % e], {}

    required, optional, blind, self_set, resolved = {}, set(), [], set(), {}
    consts = _module_string_consts(tree)
    parents = _parents(tree)
    for node in ast.walk(tree):
        if isinstance(node, ast.Assign):
            for target in node.targets:
                if isinstance(target, ast.Subscript) and _is_environ(target.value):
                    k = _literal(target.slice)
                    if k:
                        self_set.add(k)
        if isinstance(node, ast.Call):
            f = node.func
            if isinstance(f, ast.Attribute) and isinstance(f.value, ast.Attribute) and f.value.attr == "environ":
                if f.attr == "setdefault" and node.args:
                    k = _literal(node.args[0])
                    if k:
                        self_set.add(k)
                elif f.attr == "update" and node.args and isinstance(node.args[0], ast.Dict):
                    for kk in node.args[0].keys:
                        k = _literal(kk)
                        if k:
                            self_set.add(k)
                elif f.attr in ("items", "keys", "values"):
                    # A COPY THAT SUBTRACTS IS NOT A BLIND READ. Iterating the environment to hand a child process the
                    # same one minus a few names requires nothing of the workflow, so reporting it as undecidable was a
                    # false positive on a real self-test (commit_identity_check.py strips the GIT_* identity variables
                    # so a fixture commit cannot inherit the sandbox identity). A copy that keeps keys by name is blind.
                    if not _is_environment_copy(node, parents):
                        blind.append("iterates os.environ at line %d" % node.lineno)
            if isinstance(f, ast.Attribute) and f.attr == "putenv" and isinstance(f.value, ast.Name) \
                    and f.value.id == "os" and node.args:
                k = _literal(node.args[0])
                if k:
                    self_set.add(k)
            getter = (isinstance(f, ast.Attribute) and f.attr == "get" and _is_environ(f.value)) or \
                     (isinstance(f, ast.Attribute) and f.attr == "getenv" and isinstance(f.value, ast.Name)
                      and f.value.id == "os")
            if getter:
                if not node.args:
                    blind.append("reads the environment with no key at line %d" % node.lineno)
                else:
                    arg = node.args[0]
                    k = _literal(arg)
                    if k is None and isinstance(arg, ast.Name):
                        k = consts.get(arg.id)
                    if k is None and isinstance(arg, ast.Name):
                        keys = _comprehension_keys(arg.id, node, parents)
                        if keys:
                            for kk in keys:
                                optional.add(kk)
                                resolved.setdefault(kk, "a comprehension over a literal set of names")
                            continue
                    if k is None:
                        blind.append("reads the environment through a key it computes, at line %d" % node.lineno)
                    elif len(node.args) > 1:
                        optional.add(k)
                        resolved.setdefault(k, "a default argument")
                    elif _or_fallback(node, parents):
                        optional.add(k)
                        resolved.setdefault(k, "an or fallback")
                    else:
                        required.setdefault(k, node.lineno)
        if isinstance(node, ast.Subscript) and _is_environ(node.value) and isinstance(node.ctx, ast.Load):
            k = _literal(node.slice)
            if k is None and isinstance(node.slice, ast.Name):
                k = consts.get(node.slice.id)
            if k is None:
                blind.append("reads the environment through a key it computes, at line %d" % node.lineno)
            else:
                required.setdefault(k, node.lineno)
    for k in self_set:
        required.pop(k, None)
        resolved.pop(k, None)
    return required, optional, blind, resolved


def invoked_python(run):
    return re.findall(r"python3\s+(?:\./)?([\w./-]+\.py)", run or "")


def gh_env_writes(run):
    return set(re.findall(r"([A-Za-z_][A-Za-z0-9_]*)=[^\n]*>>\s*\"?\$GITHUB_ENV\"?", run or ""))


# A SCRIPT THAT RUNS OTHER CHECKS FROM A LIST OF ITS OWN. qa-host.yml invokes host_all.py, and host_all.py runs every
# check in its CHECKS list through subprocess: a read gate_entry_check.py needs is a read the Host checks step needs,
# and a check that only looks at the workflow's own `python3 ...` tokens cannot see the list inside the runner. That is
# how a3f5916 shipped a build arm whose credential was never mapped: the step read nothing, and every entry was refused
# with "no GITHUB_TOKEN" in a red that looked like five stale hashes.
# No name list: a script that names other checks in a CHECKS list IS a runner, so a new runner needs no entry here and
# cannot be forgotten. That is the same mistake this closure exists to fix, one level up.


def runner_targets(script, root="."):
    """The python scripts a runner invokes from its own list, as workflow-level script tokens."""
    try:
        with open(script, encoding="utf-8") as f:
            text = f.read()
    except OSError:
        return []
    m = re.search(r"^CHECKS\s*=\s*\[", text, re.M)
    if not m:
        return []
    body = text[m.end():]
    end = re.search(r"^\]\s*$", body, re.M)
    if end:
        body = body[:end.start()]
    out = []
    # TWO SHAPES, BOTH REAL. A check is named either as its own argument - [PY, 'tools/qa/ref_lint.py'] - or inside a
    # shell string the runner hands to bash(), 'python3 tools/qa/gate_entry_check.py --self-test\npython3 ...'. The
    # second shape is how the entry check is named, and reading only the first missed the very script this closure
    # exists for.
    toks = re.findall(r"[\"']([\w./-]+\.py)[\"']", body)
    toks += re.findall(r"python3\s+(?:\./)?([\w./-]+\.py)", body)
    for tok in toks:
        p = resolve_script(tok, root)
        if p and os.path.abspath(p) != os.path.abspath(script):
            out.append(tok)
    return out


def resolve_script(token, root=".", cwd="."):
    """The script a token names, resolved the way the shell will: from the directory the step is standing in.

    THE CD IS PART OF THE PATH. qa-ledger.yml's collect job does `cd ledger` and then calls `python3 ../tools/qa/
    ledger_readme.py`, which is the tree's own script reached by a relative path - and this check, resolving every
    token from the repository root, read it as a script that does not exist. A file that is there cannot be a
    defect, and a check that says it is teaches the next reader to disbelieve the check.
    """
    base = os.path.normpath(os.path.join(root, cwd))
    if "/" in token:
        p = os.path.normpath(os.path.join(base, token))
        return p if os.path.exists(p) else None
    # A BARE NAME IS EITHER BESIDE THE STEP OR IN tools/qa. `cd tools/qa && python3 doc_rows_check.py` names the file
    # it is standing in, and every other step names a check in tools/qa from the root; both are the shell's own
    # resolution, and reading only the second called the first a missing file.
    for p in (os.path.join(base, token), os.path.join(base, "tools", "qa", token),
              os.path.join(root, "tools", "qa", token)):
        if os.path.exists(p):
            return p
    return None


def invoked_python_with_cwd(run, start="."):
    """[(token, cwd)] for each python3 invocation, with the directory the block has cd'd into at that line.

    The walk starts in the step's working-directory, because that is where the shell starts: qa-ledger.yml's append
    step runs in ledger/ and opens with `cd ..`. A literal cd is tracked; one built from a variable or a substitution
    is not followed, because its value is not in the text and guessing it is how a check starts resolving paths
    nobody wrote.
    """
    out, cwd = [], start
    for line in (run or "").splitlines():
        stripped = line.strip()
        m = re.match(r"cd\s+([\w./-]+)\s*(?:&&|;|$)", stripped)
        if m and not m.group(1).startswith(("$", "-")):
            cwd = os.path.normpath(os.path.join(cwd, m.group(1)))
        for token in invoked_python(line):
            out.append((token, cwd))
    return out


def check_workflow(path, root=".", out=sys.stdout):
    """(problems, notes) for one workflow file."""
    try:
        with open(path, encoding="utf-8") as f:
            doc = yaml.safe_load(f.read())
    except (OSError, yaml.YAMLError) as e:
        return ["%s: cannot be read as YAML (%s)" % (path, e)], []
    if not isinstance(doc, dict):
        return ["%s: is not a workflow document" % path], []

    problems, notes = [], []
    base = set((doc.get("env") or {}).keys())
    for job_name, job in (doc.get("jobs") or {}).items():
        if not isinstance(job, dict):
            continue
        job_env = set((job.get("env") or {}).keys())
        written = set()
        reported_groups = set()
        for step in job.get("steps") or []:
            if not isinstance(step, dict):
                continue
            run = step.get("run") or ""
            step_name = step.get("name") or "(unnamed step)"
            reachable = base | job_env | set((step.get("env") or {}).keys()) | written
            tokens = invoked_python_with_cwd(run, step.get("working-directory") or ".")
            for token, tok_cwd in list(tokens):
                sc = resolve_script(token, root, tok_cwd)
                targets = runner_targets(sc, root) if sc else []
                if not targets:
                    continue
                # ONLY A STEP THAT REALLY RUNS THE CHECKS. `host_all.py --self-test` runs each check's own fixtures, and
                # a self-test runs where its author runs it, with that environment: its reads are not the step's. The
                # requirement is the list of checks a step runs, so the closure follows an invocation that is not a
                # self-test - the same distinction the docstring above draws.
                if any("--self-test" not in ln for ln in run.splitlines() if os.path.basename(sc) in ln):
                    tokens.extend((t, ".") for t in targets)
            for token, tok_cwd in tokens:
                script = resolve_script(token, root, tok_cwd)
                if script is None:
                    problems.append("%s: job %s, step %r invokes %s, which is not in tools/qa"
                                    % (path, job_name, step_name, token))
                    continue
                required, _optional, blind, resolved = env_reads(script)
                if required is None:
                    problems.append("%s: job %s runs %s, which %s" % (path, job_name, script, "; ".join(blind)))
                    continue
                for b in blind:
                    problems.append("%s: %s %s, so whether the step that runs it satisfies that read cannot be "
                                    "decided here" % (path, os.path.basename(script), b))
                # A READ THE SCRIPT ITSELF GIVES A FALLBACK IS NOT A MAPPING THE WORKFLOW OWES, AND IT SAYS SO. Two
                # shapes produced five defects on a tree where nothing was wrong: `os.environ.get("KP_KEYMAP_LIB") or
                # <default>` (the fallback is in the expression) and `[os.environ.get(k) for k in ("A", "B")]` (one
                # call, a literal set of names). Neither asks the workflow for anything, so neither is a defect - but a
                # silent pass would hide which read was resolved and how, so each one is named in a note.
                for var in sorted(resolved):
                    if var in required or var in reachable:
                        continue
                    notes.append("%s: %s reads %s, resolved by %s, not by env"
                                 % (path, os.path.basename(script), var, resolved[var]))
                for var in sorted(required):
                    # A DECLARED OPTIONAL READ THAT IS MAPPED IS A DEFECT, NOT A SATISFIED READ. The declaration says the
                    # workflow must NOT map this switch - SABOTAGE turns a real check into a deliberate pass, or a
                    # collector into a deliberate failure - and until this branch existed the declaration was consulted
                    # only where the mapping was absent. Anyone who mapped it later got a green and a comment quietly
                    # disagreeing with the tree, which is the silent-green shape this file exists to catch.
                    declared_mapped = DECLARED_OPTIONAL.get((os.path.basename(script), var))
                    if declared_mapped and var in reachable:
                        problems.append("%s: job %s, step %r maps %s for %s, which is declared optional here and must "
                                        "not be mapped: %s"
                                        % (path, job_name, step_name, var, os.path.basename(script), declared_mapped))
                        continue
                    if var in PROVIDED_BY_ACTIONS or var in reachable:
                        continue
                    group = next((g for g in ALTERNATIVES if var in g), None)
                    if group is not None:
                        hit = sorted(set(group) & reachable)
                        if hit:
                            notes.append("%s: %s reads %s, satisfied by the %s mapped in job %s"
                                         % (path, os.path.basename(script), var, hit[0], job_name))
                            continue
                        # One line per group per step: the second member of the group is the same defect.
                        if (job_name, step_name, os.path.basename(script), group) in reported_groups:
                            continue
                        reported_groups.add((job_name, step_name, os.path.basename(script), group))
                        neither = " nor ".join(group)
                        problems.append("%s: job %s, step %r runs %s, which reads %s, and neither %s is mapped there"
                                        % (path, job_name, step_name, os.path.basename(script), var, neither))
                        continue
                    declared = DECLARED_OPTIONAL.get((os.path.basename(script), var))
                    if declared:
                        notes.append("%s: %s reads %s, declared optional here: %s"
                                     % (path, os.path.basename(script), var, declared))
                        continue
                    problems.append("%s: job %s, step %r runs %s, which reads %s, and nothing maps it there (the "
                                    "step's env, its job's env, the workflow's env and $GITHUB_ENV were all checked)"
                                    % (path, job_name, step_name, os.path.basename(script), var))
            written |= gh_env_writes(run)
    # A step that invokes the same script twice (its self-test, then the check) is one requirement, not two.
    return list(dict.fromkeys(problems)), list(dict.fromkeys(notes))


# ---------------------------------------------------------------- self-test

_SELF_TEST_CASES = []


def _case(name, workflow, script, want_problems, want_substrings, want_notes=0, script_name="probe.py", extra=None):
    _SELF_TEST_CASES.append((name, workflow, script, want_problems, want_substrings, want_notes, script_name, extra))


def _wf(steps, job_env=None, wf_env=None):
    import json
    lines = ["name: t", "on: workflow_dispatch"]
    if wf_env:
        lines.append("env:")
        lines.append("  %s: x" % wf_env)
    lines.append("jobs:")
    lines.append("  a:")
    lines.append("    runs-on: ubuntu-latest")
    if job_env:
        lines.append("    env:")
        lines.append("      %s: x" % job_env)
    lines.append("    steps:")
    for i, (name, run, env) in enumerate(steps):
        lines.append("      - name: %s" % json.dumps(name))
        if env:
            lines.append("        env:")
            lines.append("          %s: x" % env)
        lines.append("        run: |")
        for ln in run.split("\n"):
            lines.append("          " + ln)
    return "\n".join(lines) + "\n"


_READS_TOKEN = 'import os\nT = os.environ.get("GITHUB_TOKEN")\n'
_RUN = "python3 tools/qa/probe.py"

_case("mapped in the step", _wf([("check", _RUN, "GITHUB_TOKEN")]), _READS_TOKEN, 0, [])
_case("mapped in the job", _wf([("check", _RUN, None)], job_env="GITHUB_TOKEN"), _READS_TOKEN, 0, [])
_case("mapped in the workflow", _wf([("check", _RUN, None)], wf_env="GITHUB_TOKEN"), _READS_TOKEN, 0, [])
_case("written to GITHUB_ENV by an earlier step",
      _wf([("setup", 'echo "GITHUB_TOKEN=x" >> "$GITHUB_ENV"', None), ("check", _RUN, None)]),
      _READS_TOKEN, 0, [])
_case("nothing maps it", _wf([("check", _RUN, None)]), _READS_TOKEN, 1,
      ["reads GITHUB_TOKEN", "probe.py", "neither GITHUB_TOKEN nor GH_TOKEN is mapped there"])
_case("mapped in another step of the same job only",
      _wf([("first", _RUN, "GITHUB_TOKEN"), ("second", _RUN, None)]), _READS_TOKEN, 1, ["step 'second'"])
_case("read with a fallback", _wf([("check", _RUN, None)]),
      'import os\nT = os.environ.get("GITHUB_TOKEN", "")\n', 0, [])
_case("assigned by the script itself", _wf([("check", _RUN, None)]),
      'import os\nos.environ["SELF"] = "1"\nT = os.environ["SELF"]\n', 0, [])
_case("GITHUB_TOKEN is not provided by the runner", _wf([("check", _RUN, None)]), _READS_TOKEN, 1,
      ["GITHUB_TOKEN"])
_case("GITHUB_REPOSITORY is provided by the runner", _wf([("check", _RUN, None)]),
      'import os\nR = os.environ["GITHUB_REPOSITORY"]\n', 0, [])
_case("GH_TOKEN satisfied by the GITHUB_TOKEN mapping", _wf([("check", _RUN, "GITHUB_TOKEN")]),
      'import os\nT = os.environ.get("GH_TOKEN")\n', 0, [], want_notes=1)
_case("GH_TOKEN with neither mapped", _wf([("check", _RUN, None)]),
      'import os\nT = os.environ.get("GH_TOKEN")\n', 1, ["reads GH_TOKEN", "neither GITHUB_TOKEN nor GH_TOKEN"])
_case("a computed key", _wf([("check", _RUN, None)]),
      'import os\nk = "GITHUB_" + "TOKEN"\nT = os.environ.get(k)\n', 1, ["through a key it computes"])
# A KEY SPELLED WITH A NAME IS NOT A COMPUTED KEY. prepush.py reads `os.environ.get(WALK_BASE_ENV)` and the name holds
# the literal one assignment above it. Both directions are held: resolved when it is mapped, and still a defect naming
# the variable when it is not - a resolution that could only ever silence a read would be the same false green.
_case("a key spelled with a module constant, mapped", _wf([("check", _RUN, "GITHUB_TOKEN")]),
      'import os\nK = "GITHUB_TOKEN"\nT = os.environ.get(K)\n', 0, [])
_case("a key spelled with a module constant, not mapped", _wf([("check", _RUN, None)]),
      'import os\nK = "GITHUB_TOKEN"\nT = os.environ.get(K)\n', 1,
      ["reads GITHUB_TOKEN", "neither GITHUB_TOKEN nor GH_TOKEN is mapped there"])
_case("a module constant built by an expression stays computed", _wf([("check", _RUN, None)]),
      'import os\nK = "GITHUB_" + "TOKEN"\nT = os.environ.get(K)\n', 1, ["through a key it computes"])
# AN `or` FALLBACK IS A FALLBACK. `os.environ.get("KP_KEYMAP_LIB") or <path>` tolerates absence in the expression, and
# the second case holds the other direction: in `x or os.environ.get("Y")` a missing Y still leaves None, so that read
# has no fallback and stays required.
_case("a read with an or fallback", _wf([("check", _RUN, None)]),
      'import os\nP = os.environ.get("KP_KEYMAP_LIB") or "/lib/keycodes.inc.sh"\n', 0, [], want_notes=1)
_case("an or whose read is the last arm has no fallback", _wf([("check", _RUN, None)]),
      'import os\nP = "" or os.environ.get("KP_KEYMAP_LIB")\n', 1, ["reads KP_KEYMAP_LIB"])
# ONE CALL, THREE VARIABLES: `[os.environ.get(k) for k in ("A", "B")]`. The literal tuple is the set of names, and the
# results are filtered for falsy ones, which is the fallback. A comprehension over a computed iterable stays undecidable.
_case("a comprehension over a literal tuple of keys", _wf([("check", _RUN, None)]),
      'import os\nR = [os.environ.get(k) for k in ("ANDROID_SDK_ROOT", "ANDROID_HOME")]\nR = [r for r in R if r]\n',
      0, [], want_notes=2)
_case("a comprehension whose keys are computed", _wf([("check", _RUN, None)]),
      'import os\nnames = ["A"]\nR = [os.environ.get(k) for k in names]\n', 1, ["through a key it computes"])
_case("iterating the environment", _wf([("check", _RUN, None)]),
      'import os\nfor k in os.environ.items():\n    pass\n', 1, ["iterates os.environ"])
# A COPY THAT SUBTRACTS NAMES IS NOT A READ. The shape that produced three false defects at af6769cb: a self-test
# handing a child process the same environment minus the four GIT_* identity variables, so a fixture commit cannot
# inherit the sandbox identity. Nothing there is required of a workflow, and the blind branch said otherwise on every
# workflow that runs the file.
_case("a copy of the environment with names removed", _wf([("check", _RUN, None)]),
      'import os\nenv = {k: v for k, v in os.environ.items()\n'
      '       if k not in ("GIT_AUTHOR_NAME", "GIT_COMMITTER_NAME")}\n', 0, [])
_case("a copy that removes names with != and not ==", _wf([("check", _RUN, None)]),
      'import os\nenv = {k: v for k, v in os.environ.items()\n'
      '       if k != "GIT_AUTHOR_NAME" and not k == "GIT_AUTHOR_EMAIL"}\n', 0, [])
_case("a copy that keeps one name is still a read", _wf([("check", _RUN, None)]),
      'import os\nenv = {k: v for k, v in os.environ.items() if k == "GH_TOKEN"}\n', 1,
      ["iterates os.environ"])
_case("a declared optional read that IS mapped is a defect",
      _wf([("check", "python3 tools/qa/emit_cost_check.py", "SABOTAGE")]),
      'import os\nS = os.environ.get("SABOTAGE")\n', 1,
      ["maps SABOTAGE for emit_cost_check.py, which is declared optional here and must not be mapped"],
      script_name="emit_cost_check.py"),
_case("a declared optional read", _wf([("check", "python3 tools/qa/ledger_collect.py", None)]),
      'import os\nS = os.environ.get("SABOTAGE")\n', 0, [], want_notes=1, script_name="ledger_collect.py")
_case("a script that is not there", _wf([("check", "python3 tools/qa/missing.py", None)]), _READS_TOKEN, 1,
      ["is not in tools/qa"])
# THE STEP'S OWN CD IS PART OF THE PATH. qa-ledger.yml's collect job stands in the ledger branch and calls the tree's
# script as ../tools/qa/ledger_readme.py; resolved from the repository root that reads as a missing file, and the
# check reported the tree's own script as absent.
_case("a step that cd's and calls the tree by a relative path",
      _wf([("ledger", "cd ledger\npython3 ../tools/qa/probe.py", None)]), "x = 1\n", 0, [])
_case("a missing file behind a cd is still missing",
      _wf([("ledger", "cd ledger\npython3 ../tools/qa/missing.py", None)]), "x = 1\n", 1,
      ["is not in tools/qa"])
# THE CHECK A RUNNER RUNS IS THE STEP'S CHECK. host_all.py runs every check in its CHECKS list; the workflow names the
# runner, so a read one of those checks needs is a read the step needs, and looking only at the workflow's own tokens
# missed it - a3f5916 shipped a build arm whose token was never mapped and read nothing in 29 problems' worth of red.
_RUNNER = ("CHECKS = [\n"
           "    ('one', ['python3 tools/qa/probe.py'], {}),\n"
           "    ('two', bash('python3 tools/qa/probe.py --self-test'), {}),\n"
           "]\n")
_case("a check the runner runs", _wf([("checks", "python3 tools/qa/probe_all.py", None)]), _RUNNER, 1,
      ["reads GITHUB_TOKEN", "probe.py"], script_name="probe_all.py", extra={"probe.py": _READS_TOKEN})
_case("the runner's own self-test only", _wf([("self-test", "python3 tools/qa/probe_all.py --self-test", None)]),
      _RUNNER, 0, [], script_name="probe_all.py", extra={"probe.py": _READS_TOKEN})


def self_test(out=sys.stdout):
    import tempfile
    if yaml is None:
        print("env_reads_check self-test: PyYAML is not installed, so the fixtures cannot be parsed", file=out)
        return 2
    failed = 0
    for name, workflow, script, want_problems, want_subs, want_notes, script_name, extra in _SELF_TEST_CASES:
        tmp = tempfile.mkdtemp(prefix="envreads-")
        try:
            os.makedirs(os.path.join(tmp, ".github", "workflows"))
            os.makedirs(os.path.join(tmp, "tools", "qa"))
            with open(os.path.join(tmp, "tools", "qa", script_name), "w", encoding="utf-8") as f:
                f.write(script)
            for fname, body in (extra or {}).items():
                with open(os.path.join(tmp, "tools", "qa", fname), "w", encoding="utf-8") as f:
                    f.write(body)
            with open(os.path.join(tmp, ".github", "workflows", "w.yml"), "w", encoding="utf-8") as f:
                f.write(workflow)
            problems, notes = check_workflow(os.path.join(tmp, ".github", "workflows", "w.yml"), root=tmp, out=out)
        finally:
            import shutil
            shutil.rmtree(tmp, ignore_errors=True)
        blob = " | ".join(problems)
        ok = len(problems) == want_problems and all(s in blob for s in want_subs) and len(notes) >= want_notes
        print("%-58s %s (%d problem(s), want %d)" % (name[:58], "ok" if ok else "WRONG", len(problems),
                                                      want_problems), file=out)
        if not ok:
            failed += 1
            for p in problems:
                print("    %s" % p, file=out)
    # THE POSITIVE IS ON DISK, NOT CONSTRUCTED FOR THIS RUN. Every case above builds its workflow in a temporary
    # directory, which proves the code can red on a case this file writes; it does not prove the parser reaches a real
    # file and resolves a real script through it. tools/qa/env_reads_fixture holds a workflow and the script it runs -
    # one required read, no fallback, nothing mapped - and the tree's own workflow glob never reaches it, because the
    # glob is .github/workflows/*.yml and this lives beside the check. It is not under fixtures/, which is the device
    # payload directory and requires a PAYLOAD declaration and a recorded-build .assert beside every file there. So the
    # positive is available on every run
    # rather than on a tree that happens to carry an unmapped read.
    fixture = os.path.join(os.path.dirname(os.path.abspath(__file__)), "env_reads_fixture")
    fixture_wf = os.path.join(fixture, ".github", "workflows", "probe.yml")
    problems, notes = check_workflow(fixture_wf, root=fixture, out=out)
    ok = len(problems) == 1 and "reads GITHUB_TOKEN" in problems[0] and "probe_fixture.py" in problems[0]
    print("%-58s %s (%d problem(s), want 1)" % ("the fixture workflow on disk", "ok" if ok else "WRONG",
                                                len(problems)), file=out)
    if not ok:
        failed += 1
        for p in problems:
            print("    %s" % p, file=out)
    total = len(_SELF_TEST_CASES) + 1
    print("env_reads_check self-test: %d of %d cases as expected" % (total - failed, total), file=out)
    return 0 if failed == 0 else 2


def main(argv):
    if "--self-test" in argv:
        return self_test()
    if yaml is None:
        print("env reads: PyYAML is not installed, so no workflow could be read and nothing was checked",
              file=sys.stderr)
        return 1
    paths = [a for a in argv[1:] if not a.startswith("-")]
    if not paths:
        paths = sorted(glob.glob(WORKFLOW_GLOB) + glob.glob(WORKFLOW_GLOB_YAML))
    if not paths:
        print("env reads: no workflow files here, so nothing was checked", file=sys.stderr)
        return 1
    bad = 0
    for path in paths:
        problems, notes = check_workflow(path)
        for n in notes:
            print("note: %s" % n)
        for p in problems:
            print("DEFECT: %s" % p)
        bad += len(problems)
    print("env reads: %d workflow(s) read, %d defect(s)" % (len(paths), bad))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
