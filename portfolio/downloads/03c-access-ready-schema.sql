-- Access-ready schema (import into Microsoft Access; not a native .accdb)
-- Tables: Departments, Staff, Requests, SlaPolicy
CREATE TABLE Departments (DepartmentID AUTOINCREMENT PRIMARY KEY, DepartmentName TEXT(80) NOT NULL);
CREATE TABLE Staff (StaffID AUTOINCREMENT PRIMARY KEY, FullName TEXT(120) NOT NULL, DepartmentID LONG, CONSTRAINT fk_staff_dept FOREIGN KEY (DepartmentID) REFERENCES Departments(DepartmentID));
CREATE TABLE SlaPolicy (Priority TEXT(10) PRIMARY KEY, TargetHours LONG NOT NULL);
CREATE TABLE Requests (RequestID TEXT(20) PRIMARY KEY, DepartmentID LONG, OwnerID LONG, Priority TEXT(10), Status TEXT(20), OpenedAt DATETIME, ClosedAt DATETIME, SlaMet YESNO);
-- Saved queries to create in Access: qry_OpenBreaches, qry_SlaByDepartment, qry_AgingBuckets
-- Forms: frm_RequestEntry (validation on Priority/Status), frm_BreachBoard
-- Reports: rpt_WeeklySla, rpt_CapacityByDepartment
