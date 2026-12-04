import time;

def strong_profile -> Profile {
    return Profile(
        gpa_unweighted="3.9",
        test_plan="sat",
        sat_total="1450",
        major1="Computer Science",
        max_price="25000",
        price_importance="must",
        income_bracket="48001-75000",
        home_zip="48104",
        distance="300",
        distance_importance="nice"
    );
}

def all_matches(result: MatchResult) -> list[CollegeMatch] {
    return result.reach + result.target + result.likely;
}

test "very selective colleges are always a reach" {
    assert bucket_for(0.04, False, "above") == "reach";
    assert bucket_for(0.10, False, "within") == "reach";
}

test "bucket rules follow the spec" {
    assert bucket_for(0.40, False, "below") == "reach";
    assert bucket_for(0.40, False, "within") == "target";
    assert bucket_for(0.60, False, "above") == "likely";
    assert bucket_for(0.30, False, "above") == "target";
    assert bucket_for(None, True, "") == "likely";
    assert bucket_for(0.80, False, "") == "likely";
    assert bucket_for(0.20, False, "") == "reach";
}

test "gpa converts to a 4.0 scale" {
    assert gpa_on_four("3.5", "4.0") == 3.5;
    assert gpa_on_four("4.5", "5.0") == 3.6;
    assert gpa_on_four("91", "100") == 3.7;
    assert gpa_on_four("", "4.0") is None;
}

test "harvard is a reach even for a perfect score" {
    profile = Profile(gpa_unweighted="4.0", test_plan="sat", sat_total="1600");
    harvard = [row for row in COLLEGES if row["unitid"] == "166027"][0];
    result = match_one(profile, harvard, [], None);
    assert result.bucket == "reach";
}

test "every match offers the chosen major and fits the budget" {
    result = match_profile(strong_profile());
    matches = all_matches(result);
    assert len(matches) > 0;
    cs = [major for major in MAJORS if major[0] == "Computer Science"][0];
    for item in matches {
        assert offers(item.unitid, cs[1]), item.name;
        assert item.net_price is not None and item.net_price <= 25000, item.name;
    }
}

test "shortlist suggests 3 reach, 4 target, 3 likely" {
    result = match_profile(strong_profile());
    assert len([item for item in result.reach if item.shortlist]) == min(3, len(result.reach));
    assert len([item for item in result.target if item.shortlist]) == min(4, len(result.target));
    assert len([item for item in result.likely if item.shortlist]) == min(3, len(result.likely));
}

test "buckets are sorted by fit" {
    result = match_profile(strong_profile());
    for group in [result.reach, result.target, result.likely] {
        fits = [item.fit for item in group];
        assert fits == sorted(fits, reverse=True);
    }
}

test "matching returns in under two seconds" {
    started = time.perf_counter();
    match_profile(strong_profile());
    assert time.perf_counter() - started < 2.0;
}

test "home state boosts in-state public schools" {
    profile = Profile(
        gpa_unweighted="3.4",
        gpa_scale="4.0",
        test_plan="none",
        undecided="yes",
        want_public="yes",
        want_private="yes",
        home_state="MI"
    );
    result = match_profile(profile);
    schools = [item for item in all_matches(result) if item.name == "Central Michigan University"];
    assert len(schools) == 1;
    assert any("home state" in reason.lower() for reason in schools[0].reasons);
}

test "a realistic student profile returns a non-empty, sensible list" {
    profile = Profile(
        gpa_unweighted="3.7",
        gpa_scale="4.0",
        test_plan="sat",
        sat_total="1350",
        undecided="no",
        major1="Computer Science",
        regions="Midwest,South",
        location_importance="nice",
        setting="suburban",
        setting_importance="nice",
        distance="300",
        distance_importance="nice",
        size_small="yes",
        size_medium="yes",
        size_large="yes",
        size_importance="nice",
        want_public="yes",
        want_private="no",
        control_importance="must",
        max_price="25000",
        price_importance="must",
        income_bracket="48001-75000",
        home_state="MI",
        home_zip="48104"
    );
    result = match_profile(profile);
    matches = all_matches(result);
    assert len(matches) > 0;
    assert len(result.reach) >= 0;
    assert len(result.target) >= 0;
    assert len(result.likely) >= 0;
    assert any(item.name == "Central Michigan University" for item in matches);
    assert any(item.name == "Michigan State University" for item in matches) or any(item.name == "University of Michigan-Ann Arbor" for item in matches);
}

test "computer science also matches colleges that file it as general computer and information sciences" {
    michigan = [row for row in COLLEGES if row["unitid"] == "170976"][0];
    assert offers("170976", [str(prefix) for prefix in chosen_majors(Profile(major1="Computer Science"))[0][1]]);
    assert must_have_failure(Profile(major1="Computer Science"), michigan, chosen_majors(Profile(major1="Computer Science")), None) == "";
}

def fake(unitid: str, name: str, fit: int, admit: float | None, price: int | None, miles: int | None) -> CollegeMatch {
    return CollegeMatch(
        unitid=unitid, name=name, city="Town", state="MI", bucket="target",
        fit=fit, admit_rate=admit, net_price=price, miles=miles
    );
}

test "sorting by fit is the default, best first" {
    items = [fake("a", "A", 60, 0.5, 1, 1), fake("b", "B", 90, 0.5, 1, 1), fake("c", "C", 75, 0.5, 1, 1)];
    assert [item.unitid for item in ranked(items, "target", "fit")] == ["b", "c", "a"];
}

test "sorting by admit rate, price, and distance goes low to high with missing values last" {
    items = [
        fake("a", "A", 60, 0.50, 30000, 200),
        fake("b", "B", 90, None, None, None),
        fake("c", "C", 75, 0.20, 10000, 50)
    ];
    assert [item.unitid for item in ranked(items, "target", "admit")] == ["c", "a", "b"];
    assert [item.unitid for item in ranked(items, "target", "price")] == ["c", "a", "b"];
    assert [item.unitid for item in ranked(items, "target", "distance")] == ["c", "a", "b"];
}

test "sorting by name is alphabetical" {
    items = [fake("z", "Zeta", 90, 0.5, 1, 1), fake("a", "Alpha", 60, 0.5, 1, 1)];
    assert [item.unitid for item in ranked(items, "target", "name")] == ["a", "z"];
}

test "the shortlist is the best fits no matter how the list is sorted" {
    items = [fake(str(n), "College " + str(n), 50 + n, 0.9 - n * 0.01, None, None) for n in range(8)];
    by_price = ranked(items, "target", "name");
    flagged = sorted([item.unitid for item in by_price if item.shortlist]);
    # SHORTLIST gives target 4 slots: the four highest fits are ids 7, 6, 5, 4.
    assert flagged == ["4", "5", "6", "7"];
}

test "an unknown sort falls back to best fit" {
    items = [fake("a", "A", 60, 0.5, 1, 1), fake("b", "B", 90, 0.5, 1, 1)];
    assert [item.unitid for item in ranked(items, "target", "nonsense")] == ["b", "a"];
}

test "a search matches name, city, or state abbreviation" {
    item = CollegeMatch(unitid="1", name="University of Michigan-Ann Arbor", city="Ann Arbor", state="MI", bucket="reach", fit=50);
    assert matches_query(item, "");
    assert matches_query(item, "  michigan ");
    assert matches_query(item, "ann arbor");
    assert matches_query(item, "mi");
    assert not matches_query(item, "ohio");
    # A state needs its full abbreviation, so "m" does not match Michigan by state alone.
    plain = CollegeMatch(unitid="2", name="Alpha", city="Town", state="MI", bucket="reach", fit=50);
    assert matches_query(plain, "MI");
    assert not matches_query(plain, "m");
}

test "a state code searches by state only, not names that contain those letters" {
    hamilton = CollegeMatch(unitid="3", name="Hamilton College", city="Clinton", state="NY", bucket="reach", fit=50);
    assert not matches_query(hamilton, "MI");
    assert matches_query(hamilton, "NY");
    assert matches_query(hamilton, "hamil");
    # Longer searches are still name and city searches.
    assert matches_query(hamilton, "clint");
}

test "filtering by state narrows the real results and the counts" {
    everything = match_profile(strong_profile());
    in_state = match_profile(strong_profile(), "MI", "fit");
    assert in_state.reach_count + in_state.target_count + in_state.likely_count > 0;
    assert in_state.reach_count + in_state.target_count + in_state.likely_count < everything.reach_count + everything.target_count + everything.likely_count;
    for item in all_matches(in_state) {
        assert item.state == "MI";
    }
}

test "a search with no matches returns empty buckets, not an error" {
    result = match_profile(strong_profile(), "zzzz-no-such-college", "fit");
    assert all_matches(result) == [];
    assert result.reach_count == 0 and result.target_count == 0 and result.likely_count == 0;
}

test "sorting real results by price is ascending in every bucket" {
    result = match_profile(strong_profile(), "", "price");
    for bucket in [result.reach, result.target, result.likely] {
        prices = [item.net_price for item in bucket if item.net_price is not None];
        assert prices == sorted(prices);
    }
}

test "sorting by distance without a ZIP explains why" {
    result = match_profile(Profile(gpa_unweighted="3.5"), "", "distance");
    assert any("ZIP" in note for note in result.notes);
}

test "net price uses the bracket, then the overall price, then the bracket mean" {
    college = {
        "net_price": 20000,
        "net_price_0_30k": 5000,
        "net_price_30_48k": None,
        "net_price_48_75k": 15000,
        "net_price_75_110k": None,
        "net_price_110k_plus": None
    };
    assert net_price_for(college, "0-30000") == 5000.0;
    assert net_price_for(college, "") == 20000.0;
    # Bracket asked for has no data: fall back to the overall price.
    assert net_price_for(college, "30001-48000") == 20000.0;
    college["net_price"] = None;
    assert net_price_for(college, "") == 10000.0;
    college["net_price_0_30k"] = None;
    college["net_price_48_75k"] = None;
    assert net_price_for(college, "") is None;
}

test "most colleges now have a net price without an income bracket" {
    priced = [row for row in COLLEGES if net_price_for(row, "") is not None];
    assert len(priced) > 0.9 * len(COLLEGES);
}

test "college detail scores a college like the results list" {
    profile = Profile(gpa_unweighted="3.9", test_plan="sat", sat_total="1450", major1="Computer Science", home_zip="48104");
    detail = college_detail("170976", profile);
    assert detail.found;
    assert detail.college["name"] == "University of Michigan-Ann Arbor";
    listed = [item for item in all_matches(match_profile(profile)) if item.unitid == "170976"];
    if listed {
        assert detail.bucket == listed[0].bucket;
        assert detail.fit == listed[0].fit;
    }
    assert detail.net_price is not None;
    assert detail.program_count > 0;
}

test "college detail reports an unknown college as not found" {
    assert not college_detail("not-a-unitid", Profile()).found;
}

test "impossible Common Data Set rates are dropped, real ones kept" {
    row = clean_rates({"admit_rate": 0.42, "ed_admit_rate": 1.25, "in_state_admit_rate": 214.4, "out_of_state_admit_rate": -0.1, "yield_rate": None});
    assert row["admit_rate"] == 0.42;
    assert row["ed_admit_rate"] is None;
    assert row["in_state_admit_rate"] is None;
    assert row["out_of_state_admit_rate"] is None;
    assert row["yield_rate"] is None;
}

test "no loaded Common Data Set rate is above 100%" {
    for row in CDS.values() {
        for field in CDS_RATES {
            assert row[field] is None or (row[field] >= 0 and row[field] <= 1);
        }
    }
}

test "home state works with the full name the form sends" {
    assert state_code("Michigan") == "MI";
    assert state_code("mi") == "MI";
    profile = Profile(gpa_unweighted="3.4", test_plan="none", undecided="yes", home_state="Michigan");
    schools = [item for item in all_matches(match_profile(profile)) if item.name == "Central Michigan University"];
    assert len(schools) == 1 and any("home state" in reason.lower() for reason in schools[0].reasons);
}

test "weights multiply a preference and are capped" {
    plain = Profile(price_importance="nice");
    assert weight_for(plain, "price", "nice") == 1.0;
    assert weight_for(Profile(weights={"price": 2.0}), "price", "nice") == 2.0;
    assert weight_for(Profile(weights={"price": 99.0}), "price", "nice") == MAX_WEIGHT;
    assert weight_for(Profile(weights={"price": -4.0}), "price", "nice") == MIN_WEIGHT;
    # Raising a "don't care" preference turns it on.
    assert weight_for(Profile(weights={"price": 2.0}), "price", "ignore") == 2.0;
    assert weight_for(Profile(weights={"price": 0.5}), "price", "ignore") == 0.0;
}

test "weighting cost more moves cheaper colleges up the fit ranking" {
    base = Profile(gpa_unweighted="3.8", test_plan="sat", sat_total="1400", major1="Computer Science", regions="Midwest", location_importance="nice", max_price="20000", price_importance="nice", income_bracket="48001-75000");
    heavy = Profile(gpa_unweighted="3.8", test_plan="sat", sat_total="1400", major1="Computer Science", regions="Midwest", location_importance="nice", max_price="20000", price_importance="nice", income_bracket="48001-75000", weights={"price": 3.0, "location": 0.0});
    def cheap_share(profile: Profile) -> float {
        top = sorted(passing_colleges(profile), key=lambda (item: CollegeMatch) -> int { return -item.fit; })[:40];
        return len([item for item in top if item.net_price is not None and item.net_price <= 20000]) / len(top);
    }
    assert cheap_share(heavy) >= cheap_share(base);
}

test "the starting list is the shortlist: 3 reach, 4 target, 3 likely" {
    picks = starting_list(strong_profile());
    assert len(picks) == 10;
    assert len([item for item in picks if item.bucket == "reach"]) == 3;
    assert len([item for item in picks if item.bucket == "target"]) == 4;
    assert len([item for item in picks if item.bucket == "likely"]) == 3;
    assert all(item.shortlist for item in picks);
}

test "the starting list matches the Explore shortlist exactly" {
    explore = match_profile(strong_profile());
    flagged = sorted([item.unitid for item in all_matches(explore) if item.shortlist]);
    assert sorted([item.unitid for item in starting_list(strong_profile())]) == flagged;
}

test "the starting list is ordered reach, target, likely, best fit first" {
    picks = starting_list(strong_profile());
    order = {"reach": 0, "target": 1, "likely": 2};
    ranks = [order[item.bucket] for item in picks];
    assert ranks == sorted(ranks);
    for bucket in ["reach", "target", "likely"] {
        fits = [item.fit for item in picks if item.bucket == bucket];
        assert fits == sorted(fits, reverse=True);
    }
}

test "a small starting list still has every bucket" {
    picks = starting_list(strong_profile(), 3);
    assert sorted([item.bucket for item in picks]) == ["likely", "reach", "target"];
    assert len(starting_list(strong_profile(), 5)) == 5;
}

test "the starting list limit is kept between 1 and 10" {
    assert len(starting_list(strong_profile(), 0)) == 1;
    assert len(starting_list(strong_profile(), -4)) == 1;
    assert len(starting_list(strong_profile(), 50)) == 10;
}

test "the starting list respects the student's must-haves" {
    # strong_profile requires a net price of $25,000 or less.
    for item in starting_list(strong_profile()) {
        assert item.net_price is not None and item.net_price <= 25000;
    }
}

test "the starting list is empty, not an error, when nothing passes the must-haves" {
    impossible = Profile(gpa_unweighted="3.5", regions="Atlantis", location_importance="must");
    assert starting_list(impossible) == [];
}

test "the starting list is fast enough to show while the advisor works" {
    started = time.perf_counter();
    starting_list(strong_profile());
    assert time.perf_counter() - started < 2.0;
}

test "fit ties go to stronger evidence, then a higher graduation rate, then the name" {
    def tied(unitid: str, name: str, evidence: int, grad: float | None) -> CollegeMatch {
        return CollegeMatch(unitid=unitid, name=name, city="Town", state="MI", bucket="target", fit=90, evidence=evidence, grad_rate=grad);
    }
    items = [
        tied("a", "Alpha", 2, 0.95),
        tied("b", "Beta", 0, 0.60),
        tied("c", "Gamma", 0, 0.90),
        tied("d", "Delta", 0, None),
        tied("e", "Aardvark", 0, 0.90)
    ];
    assert [item.unitid for item in sorted(items, key=fit_order)] == ["e", "c", "b", "d", "a"];
    assert [item.unitid for item in ranked(items, "target", "fit")] == ["e", "c", "b", "d", "a"];
}

test "a sparse profile no longer gets an alphabetical list" {
    sparse = Profile(gpa_unweighted="3.85", gpa_scale="4.0", test_plan="sat", sat_total="1460", major1="Computer Science");
    top = sorted(passing_colleges(sparse), key=fit_order)[:10];
    assert [item.name for item in top] != sorted([item.name for item in top]);
    assert all(item.evidence <= 1 for item in top), "colleges with real score data come first";
}

test "places named in a message are read as regions and states" {
    assert places_named("Find me schools in California or the Midwest") == [["Midwest"], ["CA"]];
    assert sorted(places_named("colleges on the west coast, maybe new england")[0]) == ["Northeast", "West"];
    assert places_named("West Virginia please") == [[], ["WV"]];
    assert places_named("somewhere near Washington, D.C.") == [[], ["DC"]];
    assert places_named("Build me a balanced starting list.") == [[], []];
}

test "a college's name is not read as a place the student asked for" {
    assert places_named("more like the University of Michigan and Georgia Tech") == [[], []];
    assert places_named("is Ohio State a reach for me?") == [[], []];
}

test "the starting list stays in a region named in the student's message" {
    picks = starting_list(strong_profile(), 10, "Find me colleges in the Northeast");
    assert picks;
    assert all(REGION_OF[item.unitid] == "Northeast" for item in picks);
    assert all(item.net_price is not None and item.net_price <= 25000 for item in picks);
}

test "the starting list stays in a state named in the student's message" {
    picks = starting_list(strong_profile(), 10, "what about schools in Ohio?");
    assert picks;
    assert all(item.state == "OH" for item in picks);
}

test "the starting list is empty rather than wrong when nothing passes in the named place" {
    impossible = Profile(gpa_unweighted="3.5", regions="Midwest", location_importance="must");
    assert starting_list(impossible, 10, "schools in Hawaii") == [];
}

test "a message with no place gives the usual starting list" {
    plain = [item.unitid for item in starting_list(strong_profile())];
    assert [item.unitid for item in starting_list(strong_profile(), 10, "Build me a balanced starting list.")] == plain;
}
