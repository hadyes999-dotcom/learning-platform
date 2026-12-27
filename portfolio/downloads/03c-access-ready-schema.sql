-- Access-ready relational schema for the Operations & SLA system.
-- Import into Microsoft Access (Create > Query Design > SQL View, run each
-- statement). This is an Access-ready specification, not a native .accdb.
-- Dataset parity: 3,570 requests, 5 departments, 140 staff, 6 regions,
-- 4 priority tiers, categories, cost and penalty — same fields as the
-- flagship dataset used in Projects 01-03.

-- ============ Reference / dimension tables ============
CREATE TABLE Departments (
    DepartmentID    AUTOINCREMENT PRIMARY KEY,
    DepartmentName  TEXT(80) NOT NULL,
    CONSTRAINT uq_department_name UNIQUE (DepartmentName)
);

CREATE TABLE Regions (
    RegionID        AUTOINCREMENT PRIMARY KEY,
    RegionName      TEXT(40) NOT NULL,
    CONSTRAINT uq_region_name UNIQUE (RegionName)
);

CREATE TABLE Categories (
    CategoryID      AUTOINCREMENT PRIMARY KEY,
    CategoryName    TEXT(60) NOT NULL,
    CONSTRAINT uq_category_name UNIQUE (CategoryName)
);

CREATE TABLE SlaPolicy (
    Priority        TEXT(12) PRIMARY KEY,
    TargetHours     LONG NOT NULL,
    PenaltyPerBreach CURRENCY NOT NULL DEFAULT 0,
    CONSTRAINT ck_target_hours CHECK (TargetHours > 0)
);

CREATE TABLE Staff (
    StaffID         TEXT(12) PRIMARY KEY,          -- e.g. EMP-017
    FullName        TEXT(120) NOT NULL,
    DepartmentID    LONG NOT NULL,
    IsActive        YESNO NOT NULL DEFAULT True,
    CONSTRAINT fk_staff_department FOREIGN KEY (DepartmentID)
        REFERENCES Departments (DepartmentID)
);

-- ============ Fact table ============
CREATE TABLE Requests (
    RequestID       TEXT(20) PRIMARY KEY,          -- e.g. REQ-10001
    CreatedAt       DATETIME NOT NULL,
    ClosedAt        DATETIME,
    DepartmentID    LONG NOT NULL,
    RegionID        LONG,
    CategoryID      LONG NOT NULL,
    OwnerID         TEXT(12) NOT NULL,
    Priority        TEXT(12) NOT NULL,
    Status          TEXT(20) NOT NULL DEFAULT 'Open',
    SlaTargetH      LONG NOT NULL,
    ResolutionH     DOUBLE,
    SlaMet          YESNO,
    CostUSD         CURRENCY,
    PenaltyUSD      CURRENCY NOT NULL DEFAULT 0,
    CONSTRAINT fk_request_department FOREIGN KEY (DepartmentID)
        REFERENCES Departments (DepartmentID),
    CONSTRAINT fk_request_region FOREIGN KEY (RegionID)
        REFERENCES Regions (RegionID),
    CONSTRAINT fk_request_category FOREIGN KEY (CategoryID)
        REFERENCES Categories (CategoryID),
    CONSTRAINT fk_request_owner FOREIGN KEY (OwnerID)
        REFERENCES Staff (StaffID),
    CONSTRAINT fk_request_priority FOREIGN KEY (Priority)
        REFERENCES SlaPolicy (Priority),
    CONSTRAINT ck_status CHECK (Status IN ('Open','In Progress','On Hold','Closed')),
    CONSTRAINT ck_closed_after_created CHECK (ClosedAt IS NULL OR ClosedAt >= CreatedAt),
    CONSTRAINT ck_cost_nonnegative CHECK (CostUSD IS NULL OR CostUSD >= 0),
    CONSTRAINT ck_penalty_nonnegative CHECK (PenaltyUSD >= 0),
    CONSTRAINT ck_closed_has_resolution CHECK (
        Status <> 'Closed' OR (ClosedAt IS NOT NULL AND ResolutionH IS NOT NULL))
);

CREATE INDEX ix_requests_created    ON Requests (CreatedAt);
CREATE INDEX ix_requests_status     ON Requests (Status);
CREATE INDEX ix_requests_department ON Requests (DepartmentID, Status);
CREATE INDEX ix_requests_owner      ON Requests (OwnerID, Status);

-- ============ Saved queries (create each as a named Access query) ============
-- qry_SlaByDepartment
--   SELECT d.DepartmentName, Count(*) AS Requests,
--          Sum(IIf(r.Status='Closed',1,0)) AS ClosedRequests,
--          Round(100*Avg(IIf(r.Status='Closed', IIf(r.SlaMet,1,0), Null)),1) AS SlaPct,
--          Sum(r.PenaltyUSD) AS PenaltyUSD
--   FROM Departments d INNER JOIN Requests r ON r.DepartmentID = d.DepartmentID
--   GROUP BY d.DepartmentName ORDER BY 4;
--
-- qry_OpenBreaches (open and already past target; Date() keeps it dynamic)
--   SELECT r.RequestID, d.DepartmentName, r.Priority, r.OwnerID,
--          r.CreatedAt, DateDiff('h', r.CreatedAt, Now()) AS AgeHours,
--          r.SlaTargetH
--   FROM Departments d INNER JOIN Requests r ON r.DepartmentID = d.DepartmentID
--   WHERE r.Status <> 'Closed'
--     AND DateDiff('h', r.CreatedAt, Now()) > r.SlaTargetH
--   ORDER BY DateDiff('h', r.CreatedAt, Now()) DESC;
--
-- qry_AgingBuckets
--   SELECT Switch(DateDiff('d',CreatedAt,Date())<=7,'0-7d',
--                 DateDiff('d',CreatedAt,Date())<=30,'8-30d',
--                 DateDiff('d',CreatedAt,Date())<=90,'31-90d',
--                 True,'90d+') AS AgingBucket,
--          Count(*) AS OpenRequests
--   FROM Requests WHERE Status <> 'Closed'
--   GROUP BY Switch(DateDiff('d',CreatedAt,Date())<=7,'0-7d',
--                   DateDiff('d',CreatedAt,Date())<=30,'8-30d',
--                   DateDiff('d',CreatedAt,Date())<=90,'31-90d',True,'90d+');
--
-- qry_QuarterlySla
--   SELECT Year(CreatedAt) AS Yr, DatePart('q',CreatedAt) AS Qtr,
--          Count(*) AS Requests,
--          Round(100*Avg(IIf(Status='Closed',IIf(SlaMet,1,0),Null)),1) AS SlaPct
--   FROM Requests GROUP BY Year(CreatedAt), DatePart('q',CreatedAt)
--   ORDER BY 1, 2;

-- ============ Forms (specification) ============
-- frm_RequestEntry : bound to Requests; Priority/Status/Department/Region/
--   Category/Owner are combo boxes bound to the dimension tables (LimitToList
--   = Yes); CreatedAt defaults to Now(); ClosedAt/ResolutionH/SlaMet are
--   locked and set by the Close button VBA below; validation rule mirrors
--   ck_closed_after_created so bad rows cannot be saved.
-- frm_BreachBoard  : continuous form bound to qry_OpenBreaches, conditional
--   formatting red when AgeHours > 2*SlaTargetH, refresh timer 5 minutes.
-- Close-button VBA (frm_RequestEntry):
--   Private Sub cmdClose_Click()
--       If IsNull(Me.CreatedAt) Then MsgBox "Created date is required": Exit Sub
--       Me.ClosedAt = Now()
--       Me.ResolutionH = DateDiff("n", Me.CreatedAt, Me.ClosedAt) / 60
--       Me.SlaMet = (Me.ResolutionH <= Me.SlaTargetH)
--       Me.Status = "Closed"
--       DoCmd.RunCommand acCmdSaveRecord
--   End Sub

-- ============ Reports (specification) ============
-- rpt_WeeklySla        : qry_SlaByDepartment grouped by department with
--   SlaPct conditional formatting (<90 red, 90-95 amber, >95 green) and a
--   penalty total in the report footer.
-- rpt_CapacityByDepartment : open requests per owner (Requests JOIN Staff),
--   sorted descending, with department subtotals — the 100-150 scheduling view.
