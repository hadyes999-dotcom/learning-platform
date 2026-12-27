Attribute VB_Name = "ReportAutomation"
Option Explicit
Public Sub BuildWeeklyReport()
    Dim ws As Worksheet: Set ws = ThisWorkbook.Worksheets("Requests")
    Dim lastRow As Long: lastRow = ws.Cells(ws.Rows.Count, "A").End(xlUp).Row
    ws.Range("A4:I" & lastRow).AutoFilter Field:=7, Criteria1:="<>Closed"
    ThisWorkbook.Worksheets("Dashboard").Range("A1").Value = "Backlog refreshed " & Format(Now, "yyyy-mm-dd hh:nn")
    MsgBox "Weekly backlog report is ready.", vbInformation
End Sub
