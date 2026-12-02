unit KneeData;

{ Data loading and trial segmentation for the knee pendulum test.
  File format: two whitespace-separated columns (time in s, knee angle in deg),
  no header. Knee angle: 0 deg = leg extended (horizontal), ~73 deg = rest. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

const
  SIM_H = 0.001;   // integration step (s); every data timestamp is a multiple

type
  TTrial = record
    StartTime: Double;          // absolute time of first sample (s)
    Omega0: Double;             // initial angular velocity (rad/s) at T[0]
    T: array of Double;         // relative time (s), T[0] = 0
    Theta: array of Double;     // rad, model convention (from vertical)
    Step: array of Integer;     // round(T/SIM_H), strictly increasing
  end;
  TTrialArray = array of TTrial;

function KneeDegToTheta(Deg: Double): Double;
function ThetaToKneeDeg(Th: Double): Double;
function LoadKneeData(const FileName: string; out Trials: TTrialArray;
                      out ErrMsg: string): Boolean;

implementation

function KneeDegToTheta(Deg: Double): Double;
begin
  Result := (90 - Deg) * Pi / 180;
end;

function ThetaToKneeDeg(Th: Double): Double;
begin
  Result := 90 - Th * 180 / Pi;
end;

const
  RELEASE_DEG  = 15.0;   // a trial starts where the knee angle rises through this
  TRIAL_LENGTH = 10.0;   // seconds of data per trial

function LoadKneeData(const FileName: string; out Trials: TTrialArray;
                      out ErrMsg: string): Boolean;
var
  SL, Parts: TStringList;
  FS: TFormatSettings;
  Time, Deg: array of Double;
  N, i, j, k, Cnt, LineNo: Integer;
  Line: string;
begin
  Trials := nil;
  ErrMsg := '';
  Result := False;
  if not FileExists(FileName) then
  begin
    ErrMsg := 'File not found: ' + FileName;
    Exit;
  end;

  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  FS.ThousandSeparator := #0;

  SL := TStringList.Create;
  Parts := TStringList.Create;
  try
    try
      SL.LoadFromFile(FileName);
    except
      on E: Exception do
      begin
        ErrMsg := 'Cannot read file: ' + E.Message;
        Exit;
      end;
    end;
    Parts.Delimiter := ' ';
    Parts.StrictDelimiter := False;
    SetLength(Time, SL.Count);
    SetLength(Deg, SL.Count);
    N := 0;
    for LineNo := 0 to SL.Count - 1 do
    begin
      Line := Trim(StringReplace(SL[LineNo], #9, ' ', [rfReplaceAll]));
      if Line = '' then Continue;
      Parts.DelimitedText := Line;
      if (Parts.Count < 2) or
         not TryStrToFloat(Parts[0], Time[N], FS) or
         not TryStrToFloat(Parts[1], Deg[N], FS) then
      begin
        ErrMsg := Format('Cannot parse line %d: "%s"', [LineNo + 1, SL[LineNo]]);
        Exit;
      end;
      Inc(N);
    end;
  finally
    Parts.Free;
    SL.Free;
  end;

  { Find releases and build trials }
  for i := 1 to N - 1 do
    if (Deg[i] >= RELEASE_DEG) and (Deg[i - 1] < RELEASE_DEG) then
    begin
      { The trial starts at the first sample at or above 15 deg, not at the
        hold point: the examiner lets go gradually (~0.2 s), which a model
        released from rest cannot follow. The initial velocity comes from a
        central difference of the measured angle. }
      j := i;
      if j + 1 >= N then Break;
      Cnt := 0;
      while (j + Cnt < N) and (Time[j + Cnt] - Time[j] <= TRIAL_LENGTH + 1e-9) do
        Inc(Cnt);
      SetLength(Trials, Length(Trials) + 1);
      with Trials[High(Trials)] do
      begin
        StartTime := Time[j];
        Omega0 := (KneeDegToTheta(Deg[j + 1]) - KneeDegToTheta(Deg[j - 1])) /
                  (Time[j + 1] - Time[j - 1]);
        SetLength(T, Cnt);
        SetLength(Theta, Cnt);
        SetLength(Step, Cnt);
        for k := 0 to Cnt - 1 do
        begin
          Step[k] := Round((Time[j + k] - Time[j]) / SIM_H);
          T[k] := Step[k] * SIM_H;   // exact multiple of h (removes FP noise)
          Theta[k] := KneeDegToTheta(Deg[j + k]);
        end;
      end;
    end;

  if Length(Trials) = 0 then
  begin
    ErrMsg := 'No leg-drop trial found (angle never rises through 15 deg).';
    Exit;
  end;
  Result := True;
end;

end.
