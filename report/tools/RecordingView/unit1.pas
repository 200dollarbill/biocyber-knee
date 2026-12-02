unit Unit1;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Forms, Graphics, TAGraph, TASeries, KneeData;

type
  TDoubleArray = array of Double;

  TForm1 = class(TForm)
    Chart1: TChart;
    procedure FormCreate(Sender: TObject);
  end;

var
  Form1: TForm1;

function RunCheck(const FileName: string): Integer;

implementation

{$R *.lfm}

const
  DEFAULT_FILE = '../../../passsive2 (1).DAT';

function ResolveFile(const FileName: string): string;
begin
  if FileName <> '' then
    Result := FileName
  else
    Result := ExpandFileName(ExtractFilePath(ParamStr(0)) + DEFAULT_FILE);
end;

{ Whole recording: two whitespace-separated columns (time s, angle deg). }
function LoadRecording(const FileName: string; out Time, Deg: TDoubleArray;
                       out ErrMsg: string): Boolean;
var
  SL, Parts: TStringList;
  FS: TFormatSettings;
  N, i: Integer;
  Line: string;
begin
  Result := False;
  ErrMsg := '';
  Time := nil;
  Deg := nil;
  if not FileExists(FileName) then
  begin
    ErrMsg := 'File not found: ' + FileName;
    Exit;
  end;
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  SL := TStringList.Create;
  Parts := TStringList.Create;
  try
    SL.LoadFromFile(FileName);
    Parts.Delimiter := ' ';
    Parts.StrictDelimiter := False;
    SetLength(Time, SL.Count);
    SetLength(Deg, SL.Count);
    N := 0;
    for i := 0 to SL.Count - 1 do
    begin
      Line := Trim(StringReplace(SL[i], #9, ' ', [rfReplaceAll]));
      if Line = '' then Continue;
      Parts.DelimitedText := Line;
      if (Parts.Count < 2) or not TryStrToFloat(Parts[0], Time[N], FS) or
         not TryStrToFloat(Parts[1], Deg[N], FS) then
      begin
        ErrMsg := Format('Cannot parse line %d', [i + 1]);
        Exit;
      end;
      Inc(N);
    end;
    SetLength(Time, N);
    SetLength(Deg, N);
    Result := N > 0;
    if not Result then ErrMsg := 'No data in file';
  finally
    Parts.Free;
    SL.Free;
  end;
end;

function RunCheck(const FileName: string): Integer;
var
  Time, Deg: TDoubleArray;
  Trials: TTrialArray;
  Err, F: string;
  i: Integer;
begin
  Result := 1;
  F := ResolveFile(FileName);
  if not LoadRecording(F, Time, Deg, Err) then
  begin
    WriteLn(Err);
    Exit;
  end;
  WriteLn('File: ', F);
  WriteLn('Samples: ', Length(Time), '  first t = ', Time[0]:0:3,
          '  last t = ', Time[High(Time)]:0:3);
  if not LoadKneeData(F, Trials, Err) then
  begin
    WriteLn(Err);
    Exit;
  end;
  for i := 0 to High(Trials) do
    WriteLn('Trial ', i + 1, ': start ', Trials[i].StartTime:0:3, '  end ',
            (Trials[i].StartTime + Trials[i].T[High(Trials[i].T)]):0:3);
  Result := 0;
end;

procedure TForm1.FormCreate(Sender: TObject);
var
  Time, Deg: TDoubleArray;
  Trials: TTrialArray;
  Err, F: string;
  Mark: TLineSeries;
  Line: TLineSeries;
  i: Integer;
  YTop: Double;
const
  MarkColors: array[0..2] of TColor = (clAqua, clLime, clFuchsia);
begin
  F := ResolveFile(ParamStr(1));
  if not LoadRecording(F, Time, Deg, Err) or
     not LoadKneeData(F, Trials, Err) then
  begin
    Chart1.Title.Text.Text := Err;
    Exit;
  end;
  YTop := 0;
  for i := 0 to High(Deg) do
    if Deg[i] > YTop then YTop := Deg[i];
  YTop := Ceil(YTop / 10) * 10;

  { Dashed rectangle outline per trial (drawn first, so the data line is on top). }
  for i := 0 to High(Trials) do
  begin
    Mark := TLineSeries.Create(Chart1);
    Mark.Title := 'Trial ' + IntToStr(i + 1);
    Mark.LinePen.Color := MarkColors[i mod 3];
    Mark.LinePen.Style := psDash;
    Mark.LinePen.Width := 2;
    Mark.AddXY(Trials[i].StartTime, 0);
    Mark.AddXY(Trials[i].StartTime, YTop);
    Mark.AddXY(Trials[i].StartTime + Trials[i].T[High(Trials[i].T)], YTop);
    Mark.AddXY(Trials[i].StartTime + Trials[i].T[High(Trials[i].T)], 0);
    Chart1.AddSeries(Mark);
  end;

  Line := TLineSeries.Create(Chart1);
  Line.Title := 'Measured';
  Line.LinePen.Color := clRed;
  for i := 0 to High(Time) do
    Line.AddXY(Time[i], Deg[i]);
  Chart1.AddSeries(Line);
end;

end.
