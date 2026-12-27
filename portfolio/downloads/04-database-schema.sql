-- Access-ready relational schema (demonstration; no native .accdb claimed)
CREATE TABLE Employees(EmployeeID TEXT PRIMARY KEY,FullName TEXT,Team TEXT,Shift TEXT,Status TEXT);
CREATE TABLE Equipment(AssetID TEXT PRIMARY KEY,Type TEXT,Team TEXT,Custodian TEXT REFERENCES Employees(EmployeeID),Status TEXT,NextService DATE);
CREATE TABLE Assignments(ID INTEGER PRIMARY KEY,EmployeeID TEXT REFERENCES Employees(EmployeeID),AssetID TEXT REFERENCES Equipment(AssetID),AssignedOn DATE,ReturnedOn DATE);
-- Queries: overdue service, assets by custodian, employees without equipment, assignment history.
