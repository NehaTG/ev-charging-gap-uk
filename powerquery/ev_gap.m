// EV Charging Gap - Power Query (M)
// Loads DfT public charger counts and licensed plug-in vehicle counts by council,
// reshapes both to one row per council per snapshot date, joins them, and flags data issues.
// Output query name in the report: "EV Gap"

let
    // Change this to the folder holding the three CSVs from /data (keep the trailing backslash)
    Folder = "C:\path\to\ev-charging-gap-uk\data\",

    // ---------- 1. Public EV chargers by council (DfT EVCI0102a) ----------
    LoadChargers = (FileName as text, ValueName as text) as table =>
        let
            Source = Csv.Document(File.Contents(Folder & FileName), [Delimiter = ",", Encoding = 65001, QuoteStyle = QuoteStyle.Csv]),
            SkipTitleRows = Table.Skip(Source, 2),
            Promoted = Table.PromoteHeaders(SkipTitleRows, [PromoteAllScalars = true]),
            Renamed = Table.RenameColumns(Promoted, List.Zip({Table.ColumnNames(Promoted), {"LA Code", "Local Authority", "2026-01-01", "2026-04-01", "2026-07-01", "2026-10-01"}})),
            KeepRealCouncils = Table.SelectRows(Renamed, each Text.Length([LA Code]) = 9),
            Unpivoted = Table.UnpivotOtherColumns(KeepRealCouncils, {"LA Code", "Local Authority"}, "Snapshot Date", ValueName),
            Typed = Table.TransformColumnTypes(Unpivoted, {{"Snapshot Date", type date}, {ValueName, Int64.Type}}, "en-GB")
        in
            Typed,
    Chargers = LoadChargers("EVCI0102a_chargers_by_LA.csv", "Chargers"),
    RapidChargers = LoadChargers("EVCI0102b_rapid_chargers_by_LA.csv", "Rapid Chargers"),

    // ---------- 2. Licensed plug-in vehicles by council (DfT VEH0142) ----------
    VehSource = Csv.Document(File.Contents(Folder & "VEH0142_plugin_vehicles_by_LA.csv"), [Delimiter = ",", Encoding = 65001, QuoteStyle = QuoteStyle.Csv]),
    VehSkipTitleRows = Table.Skip(VehSource, 4),
    VehPromoted = Table.PromoteHeaders(VehSkipTitleRows, [PromoteAllScalars = true]),
    AllVehicleTypes = Table.SelectRows(VehPromoted, each [BodyType] = "Total" and [Fuel] = "Total"),
    VehKeepColumns = Table.SelectColumns(AllVehicleTypes, {"Keepership", "ONS Code", "2025 Q4", "2026 Q1", "2026 Q2"}),
    // Unitary councils appear twice (upper and lower tier) - keep one row each
    VehRemoveDuplicates = Table.Distinct(VehKeepColumns, {"Keepership", "ONS Code"}),
    VehUnpivoted = Table.UnpivotOtherColumns(VehRemoveDuplicates, {"Keepership", "ONS Code"}, "Quarter", "Vehicles"),
    // End-of-quarter vehicle counts line up with the next day's charger snapshot
    VehSnapshotDate = Table.AddColumn(VehUnpivoted, "Snapshot Date", each
        if [Quarter] = "2025 Q4" then #date(2026, 1, 1)
        else if [Quarter] = "2026 Q1" then #date(2026, 4, 1)
        else #date(2026, 7, 1), type date),
    VehDropQuarter = Table.RemoveColumns(VehSnapshotDate, {"Quarter"}),
    VehPivoted = Table.Pivot(VehDropQuarter, {"Company", "Private", "Total"}, "Keepership", "Vehicles"),
    VehRenamed = Table.RenameColumns(VehPivoted, {{"Company", "Company EVs"}, {"Private", "Private EVs"}, {"Total", "Plug-in Vehicles"}}),
    Vehicles = Table.TransformColumnTypes(VehRenamed, {{"Company EVs", Int64.Type}, {"Private EVs", Int64.Type}, {"Plug-in Vehicles", Int64.Type}}),

    // ---------- 3. Join on ONS code + snapshot date ----------
    JoinRapid = Table.NestedJoin(Chargers, {"LA Code", "Snapshot Date"}, RapidChargers, {"LA Code", "Snapshot Date"}, "R", JoinKind.LeftOuter),
    ExpandRapid = Table.ExpandTableColumn(JoinRapid, "R", {"Rapid Chargers"}),
    JoinVehicles = Table.NestedJoin(ExpandRapid, {"LA Code", "Snapshot Date"}, Vehicles, {"ONS Code", "Snapshot Date"}, "V", JoinKind.LeftOuter),
    ExpandVehicles = Table.ExpandTableColumn(JoinVehicles, "V", {"Plug-in Vehicles", "Private EVs", "Company EVs"}),

    // ---------- 4. Labels and data-quality flag ----------
    AddCountry = Table.AddColumn(ExpandVehicles, "Country", each
        if Text.Start([LA Code], 1) = "E" then "England"
        else if Text.Start([LA Code], 1) = "W" then "Wales"
        else if Text.Start([LA Code], 1) = "S" then "Scotland"
        else "Northern Ireland", type text),
    AddDataStatus = Table.AddColumn(AddCountry, "Data Status", each
        if [Snapshot Date] = #date(2026, 10, 1) then "Vehicle data not yet published"
        else if [#"Plug-in Vehicles"] = null then "No match - council code changed"
        else "Matched", type text)
in
    AddDataStatus
