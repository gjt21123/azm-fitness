"""Offline executable contract oracle; does not test a server or application route."""
import json
from pathlib import Path

KEYS = {"muscle_building", "weight_loss", "full_body"}


def matches(row, tab):
    version = row.get("tab_membership_version")
    if version is not None:
        members = row.get("tab_memberships")
        if (version != 1 or not isinstance(members, dict)
                or any(key not in KEYS for key in members)
                or any(value not in {"include", "exclude"}
                       for value in members.values())):
            raise ValueError("unusable membership")
        if tab == "all":
            return True
        if tab in members:
            return members[tab] == "include"
    if version is None and row.get("tab_memberships"):
        raise ValueError("unusable membership")
    if tab == "all":
        return True
    return {"muscle_building": row.get("goal") == "muscle_gain",
            "weight_loss": row.get("goal") == "fat_loss",
            "full_body": row.get("focus") == "full_body"}[tab]


def cards(rows, tab, personal):
    candidates = [row for row in rows
                  if not row.get("personal") or row["id"] == personal]
    eligible = [row for row in candidates if matches(row, tab)]
    eligible.sort(key=lambda row: (row["id"] != personal, row["order"]))
    return list(dict.fromkeys(row["id"] for row in eligible))


def main():
    fixture = json.loads((Path(__file__).parents[1] / "fixtures" /
                          "program-tab-membership.v1.json").read_text())
    for case in fixture["cases"]:
        try:
            actual = cards(case.get("rows", fixture["rows"]), case["tab"],
                           case["personal"])
        except ValueError as error:
            assert str(error) == case.get("error"), case["name"]
        else:
            assert "error" not in case, case["name"]
            assert actual == case["expected"], (case["name"], actual)
    # Explicit decisions are invariant to order/primary goal; unknown tabs intentionally use legacy.
    for row in fixture["rows"]:
        if row.get("tab_membership_version") == 1:
            for goal in ("muscle_gain", "fat_loss", "general_fitness"):
                altered = dict(row, goal=goal, order=0)
                for tab in KEYS:
                    if tab in row["tab_memberships"]:
                        assert matches(altered, tab) == matches(row, tab)
    print(f"PASS: {len(fixture['cases'])} contract vectors; explicit-decision goal/order invariance")


if __name__ == "__main__":
    main()
