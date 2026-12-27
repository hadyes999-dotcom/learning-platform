Attribute VB_Name = "SlaAutomation"
Option Explicit
' SLA automation for the Operations workbook (Project 01).
' Refreshes KPI sheet, flags breaches, and stamps the run.
Public Sub RefreshSlaDashboard()
    Dim ws As Worksheet, lastRow As Long, r As Long, breaches As Long
    Application.ScreenUpdating = False
    Set ws = ThisWorkbook.Worksheets("Clean_Data")
    lastRow = ws.Cells(ws.Rows.Count, "A").End(xlUp).Row
    For r = 2 To lastRow
        If ws.Cells(r, "H").Value = "Open" And ws.Cells(r, "I").Value > ws.Cells(r, "J").Value Then
            ws.Cells(r, "K").Value = "BREACH": breaches = breaches + 1
        Else
            ws.Cells(r, "K").Value = "OK"
        End If
    Next r
    ThisWorkbook.Worksheets("KPI_Dashboard").Range("B2").Value = Now
    ThisWorkbook.Worksheets("KPI_Dashboard").Range("B3").Value = breaches
    Application.ScreenUpdating = True
    MsgBox breaches & " open breaches flagged.", vbInformation, "SLA refresh"
End Sub
