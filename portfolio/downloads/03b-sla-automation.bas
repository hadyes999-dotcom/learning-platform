Attribute VB_Name = "SlaAutomation"
Option Explicit

' SLA automation for the Operations workbook (Project 01).
' - Finds columns by HEADER NAME (never fixed letters), so inserting a
'   column does not silently break the macro.
' - Reads/writes whole ranges as arrays (fast on thousands of rows).
' - Restores Application state on every exit path, including errors.

Private Const DATA_SHEET As String = "Clean_Data"
Private Const KPI_SHEET As String = "KPI_Dashboard"

Public Sub RefreshSlaDashboard()
    Dim ws As Worksheet, kpi As Worksheet
    Dim prevScreen As Boolean, prevCalc As XlCalculation, prevEvents As Boolean
    prevScreen = Application.ScreenUpdating
    prevCalc = Application.Calculation
    prevEvents = Application.EnableEvents

    On Error GoTo Fail
    Application.ScreenUpdating = False
    Application.Calculation = xlCalculationManual
    Application.EnableEvents = False

    Set ws = RequireSheet(DATA_SHEET)
    Set kpi = RequireSheet(KPI_SHEET)

    Dim colStatus As Long, colRes As Long, colTarget As Long, colFlag As Long
    colStatus = RequireColumn(ws, "status")
    colRes = RequireColumn(ws, "resolution_h")
    colTarget = RequireColumn(ws, "sla_target_h")
    colFlag = RequireColumn(ws, "sla_flag")

    Dim lastRow As Long
    lastRow = ws.Cells(ws.Rows.Count, colStatus).End(xlUp).Row
    If lastRow < 2 Then Err.Raise vbObjectError + 10, , "No data rows on " & DATA_SHEET

    Dim n As Long: n = lastRow - 1
    Dim statuses As Variant, resolutions As Variant, targets As Variant
    statuses = ws.Range(ws.Cells(2, colStatus), ws.Cells(lastRow, colStatus)).Value2
    resolutions = ws.Range(ws.Cells(2, colRes), ws.Cells(lastRow, colRes)).Value2
    targets = ws.Range(ws.Cells(2, colTarget), ws.Cells(lastRow, colTarget)).Value2

    Dim flags() As Variant: ReDim flags(1 To n, 1 To 1)
    Dim breaches As Long, openCount As Long, r As Long
    For r = 1 To n
        If StrComp(CStr(statuses(r, 1)), "Closed", vbTextCompare) = 0 Then
            flags(r, 1) = IIf(CDbl(resolutions(r, 1)) <= CDbl(targets(r, 1)), "MET", "BREACH")
            If flags(r, 1) = "BREACH" Then breaches = breaches + 1
        Else
            openCount = openCount + 1
            flags(r, 1) = IIf(CDbl(resolutions(r, 1)) > CDbl(targets(r, 1)), _
                              "OPEN - BREACHED", "OPEN")
            If flags(r, 1) = "OPEN - BREACHED" Then breaches = breaches + 1
        End If
    Next r
    ws.Range(ws.Cells(2, colFlag), ws.Cells(lastRow, colFlag)).Value2 = flags

    kpi.Range("B2").Value = Now                 ' last refresh stamp
    kpi.Range("B3").Value = breaches            ' total breaches
    kpi.Range("B4").Value = openCount           ' backlog
    kpi.Range("B2").NumberFormat = "yyyy-mm-dd hh:mm"

CleanExit:
    Application.ScreenUpdating = prevScreen
    Application.Calculation = prevCalc
    Application.EnableEvents = prevEvents
    Exit Sub

Fail:
    MsgBox "SLA refresh failed: " & Err.Description, vbExclamation, "SLA refresh"
    Resume CleanExit
End Sub

Private Function RequireSheet(ByVal sheetName As String) As Worksheet
    On Error Resume Next
    Set RequireSheet = ThisWorkbook.Worksheets(sheetName)
    On Error GoTo 0
    If RequireSheet Is Nothing Then
        Err.Raise vbObjectError + 11, , "Required sheet not found: " & sheetName
    End If
End Function

Private Function RequireColumn(ByVal ws As Worksheet, _
                               ByVal header As String) As Long
    Dim found As Range
    Set found = ws.Rows(1).Find(What:=header, LookIn:=xlValues, _
                                LookAt:=xlWhole, MatchCase:=False)
    If found Is Nothing Then
        Err.Raise vbObjectError + 12, , _
                  "Required column '" & header & "' not found on " & ws.Name
    End If
    RequireColumn = found.Column
End Function
