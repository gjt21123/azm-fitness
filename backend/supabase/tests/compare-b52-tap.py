#!/usr/bin/env python3
"""Compare pgTAP groups and complete failure diagnostics; ignore only known fixture UUIDs."""
import json
import re
import sys
from pathlib import Path


def groups(path):
    text = Path(path).read_text()
    pattern = r"^# Subtest: (tests\.[^\n(]+)\(\)\n(.*?)^(not ok|ok) \d+ - ([^\n]+)"
    parsed = {}
    for name, body, status, result_name in re.findall(pattern, text, re.M | re.S):
        assert name == result_name, (name, result_name)
        assert name not in parsed, name
        parsed[name] = {"status": status, "diagnostics": [
            line.strip() for line in body.splitlines()
            if re.match(r"\s*(?:not ok |#)", line)
        ] if status == "not ok" else []}
    plan = re.findall(r"^1\.\.(\d+)$", text, re.M)
    assert plan and len(parsed) == int(plan[-1]), "TAP plan/group count mismatch"
    return parsed


def signature(name, lines):
    normalized = []
    for line in lines:
        # These two tests explicitly create random fixture IDs. Retain all
        # error codes, fields, expected/actual values, labels and call contexts.
        if name == "tests.test_t154_founders_access_and_expiry" and '#         DETAIL:' in line:
            line = re.sub(r'(?<="program_release_id": ")[0-9a-f-]{36}(?=")', '<generated-release-uuid>', line)
        if name == "tests.test_t157_own_premium_state_read_path" and '#         want: founders-v1:' in line:
            line = re.sub(r'(?<=founders-v1:)[0-9a-f-]{36}$', '<generated-user-uuid>', line)
        normalized.append(line)
    return normalized


baseline, candidate = map(groups, sys.argv[1:3])
b_failed = {n for n, r in baseline.items() if r['status'] == 'not ok'}
c_failed = {n for n, r in candidate.items() if r['status'] == 'not ok'}
common = baseline.keys() & candidate.keys()
changed = [n for n in sorted(b_failed & c_failed)
           if signature(n, baseline[n]['diagnostics']) != signature(n, candidate[n]['diagnostics'])]
result = {
    'baseline_groups': len(baseline), 'candidate_groups': len(candidate),
    'baseline_failed': len(b_failed), 'candidate_failed': len(c_failed),
    'new_failures': sorted(c_failed - b_failed),
    'resolved_failures': sorted(b_failed - c_failed),
    'removed_groups': sorted(baseline.keys() - candidate.keys()),
    'added_groups': {n: candidate[n]['status'] for n in sorted(candidate.keys() - baseline.keys())},
    'common_status_changes': [n for n in sorted(common) if baseline[n]['status'] != candidate[n]['status']],
    'changed_failure_signatures': changed,
    'raw_diagnostic_differences': [n for n in sorted(b_failed & c_failed)
                                   if baseline[n]['diagnostics'] != candidate[n]['diagnostics']],
    'failure_signatures': {n: signature(n, candidate[n]['diagnostics']) for n in sorted(c_failed)},
}
print(json.dumps(result, ensure_ascii=False, indent=2))
assert not result['new_failures'] and not changed and not result['removed_groups']
assert not result['common_status_changes']
assert all(status == 'ok' for status in result['added_groups'].values())
