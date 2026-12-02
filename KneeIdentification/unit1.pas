unit Unit1;

{ Knee joint passive parameter identification.
  Sections: MODEL, INTEGRATOR, SIMULATION / OBJECTIVE, OPTIMIZER,
  SELF-TEST, UI, RENDER. The numerical routines are plain procedures so the
  --selftest mode can run them without creating the form. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Forms, Controls, Graphics, Dialogs, StdCtrls,
  ExtCtrls, ComCtrls, Grids, TAGraph, TASeries, OpenGLContext, gl, glu,
  KneeData;

{ ===== MODEL ===== }
const
  G_ACC = 9.8;                 // gravity (m/s^2)
  PHI1 = -10 * Pi / 180;       // fixed flexion-stop angle (rad)
  PHI2 = 75 * Pi / 180;        // fixed extension-stop angle (rad)
  NPAR = 3;                    // identified parameters: c, k1, k2
  K3_FIXED = 10.5;             // extension-stop gain (fixed: not excited by the data)
  K4_FIXED = 21.8;             // extension-stop exponent (fixed)

type
  TParams = array[0..NPAR - 1] of Double;
  TBody = record
    M, L: Double;              // shank+foot mass (kg) and length (m)
  end;
  { State: [0]=theta, [1]=omega, [2+i]=s_i=dtheta/dp_i, [2+NPAR+i]=v_i=domega/dp_i }
  TState = array[0..2 + 2 * NPAR - 1] of Double;

const
  PARAM_NAMES: array[0..NPAR - 1] of string = ('c', 'k1', 'k2');
  DEFAULT_PARAMS: TParams = (0.5, 1, 0.5);
  DEFAULT_MASS = 1.932;
  DEFAULT_LENGTH = 0.517;

function DefaultBody: TBody;
function Inertia(const B: TBody): Double;
function PassiveTorque(Th, Om: Double; const P: TParams): Double;
procedure Deriv(const S: TState; const P: TParams; const B: TBody;
                WithSens: Boolean; out dS: TState);

{ ===== INTEGRATOR ===== }
procedure RK4Step(var S: TState; const P: TParams; const B: TBody;
                  WithSens: Boolean);
procedure RK4StepH(var S: TState; const P: TParams; const B: TBody;
                   WithSens: Boolean; h: Double);

{ ===== SIMULATION / OBJECTIVE ===== }
type
  TSimResult = record
    Ok: Boolean;                 // False on NaN/Inf/overflow or |theta| > 10 rad
    J, RMSdeg: Double;           // J = 1/2*sum(e^2) in rad^2; RMS in degrees
    Grad: TParams;               // dJ/dp (valid only when WithSens)
    ModelTheta, Torque: array of Double;   // one per trial sample
  end;

function SimulateTrial(const Tr: TTrial; const P: TParams; const B: TBody;
                       WithSens: Boolean): TSimResult;
function NumericGradient(const Tr: TTrial; const P: TParams;
                         const B: TBody): TParams;

{ ===== OPTIMIZER ===== }
type
  TOptStatus = (osOk, osDiverged);

const
  DEFAULT_ALPHA = 0.05;
  DEFAULT_TAU = 1000;
  PARAM_MIN = 1e-4;

function MuAt(Mu0, Tau: Double; K: Integer): Double;
function SuggestMu0(const Tr: TTrial; const P: TParams; const B: TBody;
                    Alpha: Double): TParams;
function OptimizeStep(const Tr: TTrial; var P, LastGood: TParams;
                      const B: TBody; const Mu0: TParams; Tau: Double;
                      K: Integer; PrevJ: Double; out R: TSimResult): TOptStatus;

{ ===== PARAMS FILE ===== }
function FormatParamsText(const P: TParams; const B: TBody): string;
function ParseParamsText(const Txt: string; var P: TParams; var B: TBody;
                         out ErrMsg: string): Boolean;

type
  { TForm1 }
  TForm1 = class(TForm)
    btnCamApply: TButton;
    btnCheckGrad: TButton;
    btnLoad: TButton;
    btnRecall: TButton;
    btnSave: TButton;
    btnSimulate: TButton;
    btnStart: TButton;
    cbTrial: TComboBox;
    chAngle: TChart;
    chJ: TChart;
    chParams: TChart;
    dlgOpen: TOpenDialog;
    dlgParamsOpen: TOpenDialog;
    dlgParamsSave: TSaveDialog;
    edC: TEdit;
    edCamX: TEdit;
    edCamY: TEdit;
    edCamZ: TEdit;
    edK1: TEdit;
    edK2: TEdit;
    edLength: TEdit;
    edMass: TEdit;
    edMaxIter: TEdit;
    edMuC: TEdit;
    edMuK1: TEdit;
    edMuK2: TEdit;
    edPerTick: TEdit;
    edTau: TEdit;
    gbBody: TGroupBox;
    gbOptimizer: TGroupBox;
    gbParams: TGroupBox;
    gbView: TGroupBox;
    lblC: TLabel;
    lblCam: TLabel;
    lblCamY: TLabel;
    lblCamZ: TLabel;
    lblFixedK: TLabel;
    lblFixedPhi: TLabel;
    lblHdrMu: TLabel;
    lblHdrValue: TLabel;
    lblIter: TLabel;
    lblJ: TLabel;
    lblK1: TLabel;
    lblK2: TLabel;
    lblLength: TLabel;
    lblMass: TLabel;
    lblMaxIter: TLabel;
    lblPerTick: TLabel;
    lblRMS: TLabel;
    lblTau: TLabel;
    lblTrial: TLabel;
    pcCharts: TPageControl;
    pnlCam: TPanel;
    pnlLeft: TPanel;
    pnlRight: TPanel;
    pnlTop: TPanel;
    sgGrad: TStringGrid;
    srJ: TLineSeries;
    srMeasured: TLineSeries;
    srModel: TLineSeries;
    srP0: TLineSeries;
    srP1: TLineSeries;
    srP2: TLineSeries;
    tmrOpt: TTimer;
    tmrPlay: TTimer;
    tsAngle: TTabSheet;
    tsGrad: TTabSheet;
    tsJ: TTabSheet;
    tsParams: TTabSheet;
    procedure btnCamApplyClick(Sender: TObject);
    procedure btnCheckGradClick(Sender: TObject);
    procedure btnLoadClick(Sender: TObject);
    procedure btnRecallClick(Sender: TObject);
    procedure btnSaveClick(Sender: TObject);
    procedure btnSimulateClick(Sender: TObject);
    procedure btnStartClick(Sender: TObject);
    procedure cbTrialChange(Sender: TObject);
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure tmrOptTimer(Sender: TObject);
    procedure tmrPlayTimer(Sender: TObject);
  private
    FTrials: TTrialArray;
    FP, FP0, FMu0: TParams;     // current params, run start params, mu0
    FLastGood: TParams;         // last params whose J was accepted
    FB: TBody;
    FTau: Double;
    FMaxIter, FPerTick: Integer;
    FK, FStall: Integer;        // iteration counter, stalled-iteration count
    FPrevJ: Double;
    FRunning: Boolean;
    FSim: TSimResult;           // last plain simulation (for playback)
    FPlayIdx: Integer;
    FGL: TOpenGLControl;        // created at runtime (as in last year's model)
    FGLInit, FGLFailed: Boolean;
    FQuad: PGLUquadric;
    FModelDeg, FMeasDeg: Double; // shank angles from vertical (deg)
    FShowMeas: Boolean;
    FCamX, FCamY, FCamZ: Double;
    procedure GLPaint(Sender: TObject);
    procedure GLSetup;
    procedure DrawShankAndFoot;
    function CurrentTrial: Integer;
    function ReadInputs(out P, Mu0: TParams; out B: TBody; out Tau: Double;
                        out MaxIter, PerTick: Integer): Boolean;
    function ReadParamsAndBody(out P: TParams; out B: TBody): Boolean;
    procedure ShowParams(const P: TParams; const B: TBody);
    procedure ShowMu0(const Mu0: TParams);
    procedure PlotMeasured;
    procedure SuggestMuForCurrent;
    procedure DoSimulate;
    procedure SetRunning(Running: Boolean);
    procedure FinishRun(const Msg: string);
    procedure StartPlayback;
    procedure UpdateLegPose(Idx: Integer);
    function LoadDataFile(const FileName: string): Boolean;
    procedure RecallFile(const FileName: string);
  public
  end;

{ ===== SELF-TEST ===== }
function RunSelfTest(const DataFile: string): Integer;
procedure Check(const Name: string; Cond: Boolean; const Detail: string = '');

{ ===== EXPORT (report experiments) ===== }
function RunExport(const DataFile, OutDir: string): Integer;

var
  Form1: TForm1;

implementation

{$R *.lfm}

{ ===== MODEL ===== }

function DefaultBody: TBody;
begin
  Result.M := DEFAULT_MASS;
  Result.L := DEFAULT_LENGTH;
end;

{ Moment of inertia of a uniform rod about its end (the knee):
  Io = Ig + m(l/2)^2 = m*l^2/12 + m*l^2/4 = m*l^2/3 }
function Inertia(const B: TBody): Double;
begin
  Result := B.M * Sqr(B.L) / 3;
end;

{ tau_p = -c*omega + k1*exp(-k2*(theta-phi1)) - k3*exp(k4*(theta-phi2)),
  with k3, k4 fixed }
function PassiveTorque(Th, Om: Double; const P: TParams): Double;
begin
  Result := -P[0] * Om
            + P[1] * Exp(-P[2] * (Th - PHI1))
            - K3_FIXED * Exp(K4_FIXED * (Th - PHI2));
end;

{ Equation of motion  theta'' = f = (tau_p - m*g*(l/2)*sin(theta)) / I
  and, if WithSens, the sensitivity equations
    s_i' = v_i
    v_i' = df/dtheta * s_i + df/domega * v_i + df/dp_i }
procedure Deriv(const S: TState; const P: TParams; const B: TBody;
                WithSens: Boolean; out dS: TState);
var
  Th, Om, I, E1, E2, dfdTh, dfdOm: Double;
  dfdP: TParams;
  k: Integer;
begin
  FillChar(dS, SizeOf(dS), 0);
  Th := S[0];
  Om := S[1];
  I := Inertia(B);
  E1 := Exp(-P[2] * (Th - PHI1));
  E2 := Exp(K4_FIXED * (Th - PHI2));

  dS[0] := Om;
  dS[1] := (-P[0] * Om + P[1] * E1 - K3_FIXED * E2
            - B.M * G_ACC * (B.L / 2) * Sin(Th)) / I;

  if not WithSens then Exit;

  dfdTh := (-P[1] * P[2] * E1 - K3_FIXED * K4_FIXED * E2
            - B.M * G_ACC * (B.L / 2) * Cos(Th)) / I;
  dfdOm := -P[0] / I;
  dfdP[0] := -Om / I;                          // d f / d c
  dfdP[1] := E1 / I;                           // d f / d k1
  dfdP[2] := -P[1] * (Th - PHI1) * E1 / I;     // d f / d k2

  for k := 0 to NPAR - 1 do
  begin
    dS[2 + k] := S[2 + NPAR + k];
    dS[2 + NPAR + k] := dfdTh * S[2 + k] + dfdOm * S[2 + NPAR + k] + dfdP[k];
  end;
end;

{ ===== INTEGRATOR ===== }

{ Classic 4th-order Runge-Kutta on the whole state vector, step SIM_H }
procedure RK4Step(var S: TState; const P: TParams; const B: TBody;
                  WithSens: Boolean);
begin
  RK4StepH(S, P, B, WithSens, SIM_H);
end;

{ Same, with an explicit step h (used by the step-size experiment) }
procedure RK4StepH(var S: TState; const P: TParams; const B: TBody;
                   WithSens: Boolean; h: Double);
var
  K1, K2, K3, K4, Tmp: TState;
  n, j: Integer;
begin
  if WithSens then n := High(TState) else n := 1;
  Tmp := S;

  Deriv(S, P, B, WithSens, K1);
  for j := 0 to n do Tmp[j] := S[j] + 0.5 * h * K1[j];
  Deriv(Tmp, P, B, WithSens, K2);
  for j := 0 to n do Tmp[j] := S[j] + 0.5 * h * K2[j];
  Deriv(Tmp, P, B, WithSens, K3);
  for j := 0 to n do Tmp[j] := S[j] + h * K3[j];
  Deriv(Tmp, P, B, WithSens, K4);
  for j := 0 to n do
    S[j] := S[j] + h / 6 * (K1[j] + 2 * K2[j] + 2 * K3[j] + K4[j]);
end;

{ ===== SIMULATION / OBJECTIVE ===== }

{ Integrate the model over one trial with RK4 (h = SIM_H) starting from the
  first measured angle at rest. At every data sample t_k:
    e_k = theta_meas(t_k) - theta(t_k)
    J  += 1/2 e_k^2
    dJ/dp_i += -e_k * s_i(t_k)          (s_i = dtheta/dp_i) }
function SimulateTrial(const Tr: TTrial; const P: TParams; const B: TBody;
                       WithSens: Boolean): TSimResult;
var
  S: TState;
  N, k, i, StepNo: Integer;
  E, SumE2: Double;
  OldMask: TFPUExceptionMask;
begin
  Result := Default(TSimResult);
  N := Length(Tr.T);
  SetLength(Result.ModelTheta, N);
  SetLength(Result.Torque, N);
  if N = 0 then Exit;

  { Mask FP exceptions: overflow becomes Inf/NaN, which is checked below }
  OldMask := SetExceptionMask([exInvalidOp, exDenormalized, exZeroDivide,
                               exOverflow, exUnderflow, exPrecision]);
  try
    FillChar(S, SizeOf(S), 0);
    S[0] := Tr.Theta[0];
    S[1] := Tr.Omega0;
    StepNo := 0;
    SumE2 := 0;
    for k := 0 to N - 1 do
    begin
      while StepNo < Tr.Step[k] do
      begin
        RK4Step(S, P, B, WithSens);
        Inc(StepNo);
        if IsNan(S[0]) or IsInfinite(S[0]) or (Abs(S[0]) > 10) then
          Exit;
      end;
      Result.ModelTheta[k] := S[0];
      Result.Torque[k] := PassiveTorque(S[0], S[1], P);
      E := Tr.Theta[k] - S[0];
      SumE2 := SumE2 + Sqr(E);
      if WithSens then
        for i := 0 to NPAR - 1 do
          Result.Grad[i] := Result.Grad[i] - E * S[2 + i];
    end;
    Result.J := 0.5 * SumE2;
    Result.RMSdeg := Sqrt(SumE2 / N) * 180 / Pi;
    Result.Ok := not (IsNan(Result.J) or IsInfinite(Result.J));
    for i := 0 to NPAR - 1 do
      if IsNan(Result.Grad[i]) or IsInfinite(Result.Grad[i]) then
        Result.Ok := False;
  finally
    ClearExceptions(False);
    SetExceptionMask(OldMask);
  end;
end;

{ Central finite-difference gradient of J, used to validate the analytic one }
function NumericGradient(const Tr: TTrial; const P: TParams;
                         const B: TBody): TParams;
var
  Pp, Pm: TParams;
  Delta: Double;
  i: Integer;
begin
  for i := 0 to NPAR - 1 do
  begin
    Delta := 1e-6 * Max(Abs(P[i]), 1e-3);
    Pp := P; Pp[i] := P[i] + Delta;
    Pm := P; Pm[i] := P[i] - Delta;
    Result[i] := (SimulateTrial(Tr, Pp, B, False).J -
                  SimulateTrial(Tr, Pm, B, False).J) / (2 * Delta);
  end;
end;

{ ===== OPTIMIZER ===== }

{ Decaying adaptation coefficient  mu_k = mu0 / (1 + k/tau) }
function MuAt(Mu0, Tau: Double; K: Integer): Double;
begin
  Result := Mu0 / (1 + K / Tau);
end;

{ Diagonal Gauss-Newton scaling: J is approximately quadratic with curvature
  d2J/dp_i^2 ~ sum_k s_i(t_k)^2, so mu0_i = alpha / sum_k s_i(t_k)^2 gives
  every parameter a comparable step despite their very different scales. }
function SuggestMu0(const Tr: TTrial; const P: TParams; const B: TBody;
                    Alpha: Double): TParams;
var
  S: TState;
  SumS2: TParams;
  N, k, i, StepNo: Integer;
begin
  FillChar(SumS2, SizeOf(SumS2), 0);
  FillChar(S, SizeOf(S), 0);
  N := Length(Tr.T);
  if N > 0 then
  begin
    S[0] := Tr.Theta[0];
    S[1] := Tr.Omega0;
  end;
  StepNo := 0;
  for k := 0 to N - 1 do
  begin
    while StepNo < Tr.Step[k] do
    begin
      RK4Step(S, P, B, True);
      Inc(StepNo);
    end;
    for i := 0 to NPAR - 1 do
      SumS2[i] := SumS2[i] + Sqr(S[2 + i]);
  end;
  for i := 0 to NPAR - 1 do
    if (SumS2[i] > 0) and not IsNan(SumS2[i]) and not IsInfinite(SumS2[i]) then
      Result[i] := Alpha / SumS2[i]
    else
      Result[i] := 1e-6;
end;

{ One gradient-descent iteration:  p_i <- max(p_i - mu_i,k * dJ/dp_i, PARAM_MIN).
  LastGood holds the last point whose J was accepted (initialise it to the
  starting P). If the simulation at P fails or J jumps >10x, P is restored
  to LastGood and osDiverged is returned. }
function OptimizeStep(const Tr: TTrial; var P, LastGood: TParams;
                      const B: TBody; const Mu0: TParams; Tau: Double;
                      K: Integer; PrevJ: Double; out R: TSimResult): TOptStatus;
var
  i: Integer;
begin
  R := SimulateTrial(Tr, P, B, True);
  if (not R.Ok) or (R.J > 10 * PrevJ) then
  begin
    P := LastGood;
    Exit(osDiverged);
  end;
  LastGood := P;
  for i := 0 to NPAR - 1 do
    P[i] := Max(P[i] - MuAt(Mu0[i], Tau, K) * R.Grad[i], PARAM_MIN);
  Result := osOk;
end;

{ ===== PARAMS FILE ===== }

function DotFormat: TFormatSettings;
begin
  Result := DefaultFormatSettings;
  Result.DecimalSeparator := '.';
  Result.ThousandSeparator := #0;
end;

{ One "name=value" line per parameter plus m and l; '.' decimal separator,
  17 significant digits so values round-trip exactly. }
function FormatParamsText(const P: TParams; const B: TBody): string;
var
  FS: TFormatSettings;
  i: Integer;
begin
  FS := DotFormat;
  Result := '';
  for i := 0 to NPAR - 1 do
    Result := Result + PARAM_NAMES[i] + '=' +
              FloatToStrF(P[i], ffExponent, 17, 0, FS) + LineEnding;
  Result := Result + 'm=' + FloatToStrF(B.M, ffExponent, 17, 0, FS) + LineEnding;
  Result := Result + 'l=' + FloatToStrF(B.L, ffExponent, 17, 0, FS) + LineEnding;
end;

{ Missing keys keep their current value; unknown keys are ignored.
  An unparseable value fails without changing P or B. }
function ParseParamsText(const Txt: string; var P: TParams; var B: TBody;
                         out ErrMsg: string): Boolean;
var
  SL: TStringList;
  FS: TFormatSettings;
  NewP: TParams;
  NewB: TBody;
  i, j: Integer;
  Key: string;
  V: Double;
begin
  ErrMsg := '';
  Result := False;
  FS := DotFormat;
  NewP := P;
  NewB := B;
  SL := TStringList.Create;
  try
    SL.Text := Txt;
    for i := 0 to SL.Count - 1 do
    begin
      if Trim(SL[i]) = '' then Continue;
      Key := LowerCase(Trim(SL.Names[i]));
      if Key = '' then Continue;
      if not TryStrToFloat(Trim(SL.ValueFromIndex[i]), V, FS) then
      begin
        ErrMsg := Format('Invalid value for "%s": "%s"',
          [Key, Trim(SL.ValueFromIndex[i])]);
        Exit;
      end;
      if Key = 'm' then NewB.M := V
      else if Key = 'l' then NewB.L := V
      else
        for j := 0 to NPAR - 1 do
          if Key = PARAM_NAMES[j] then NewP[j] := V;
    end;
  finally
    SL.Free;
  end;
  P := NewP;
  B := NewB;
  Result := True;
end;

{ ===== SELF-TEST ===== }

var
  FailCount: Integer = 0;

procedure Check(const Name: string; Cond: Boolean; const Detail: string);
begin
  if Cond then
    WriteLn('PASS ', Name)
  else
  begin
    Inc(FailCount);
    if Detail <> '' then
      WriteLn('FAIL ', Name, ': ', Detail)
    else
      WriteLn('FAIL ', Name);
  end;
end;

function Fmt(X: Double): string;
begin
  Result := FloatToStrF(X, ffGeneral, 12, 0);
end;

procedure TestKneeData(const DataFile: string);
const
  { first sample at or above 15 deg, and its two neighbours }
  ExpStart: array[0..2] of Double = (3.422, 23.437, 42.843);
  ExpDeg: array[0..2] of Double = (15.81832, 16.78001, 19.24221);
  PrevT: array[0..2] of Double = (3.375, 23.39, 42.797);
  PrevDeg: array[0..2] of Double = (11.43814, 12.35709, 13.06196);
  NextT: array[0..2] of Double = (3.468, 23.484, 42.89);
  NextDeg: array[0..2] of Double = (22.49133, 23.66299, 27.26746);
var
  Tr: TTrialArray;
  Err, TmpFile, Line: string;
  Ok, Mono: Boolean;
  i, k: Integer;
  SL: TStringList;
begin
  WriteLn('--- KneeData tests ---');
  Ok := LoadKneeData(DataFile, Tr, Err);
  Check('data loads', Ok, Err);
  Check('3 trials found', Length(Tr) = 3, 'got ' + IntToStr(Length(Tr)));
  if Length(Tr) <> 3 then Exit;

  for i := 0 to 2 do
  begin
    Check(Format('trial %d start time', [i + 1]),
      Abs(Tr[i].StartTime - ExpStart[i]) < 1e-9, Fmt(Tr[i].StartTime));
    Check(Format('trial %d theta0', [i + 1]),
      Abs(Tr[i].Theta[0] - KneeDegToTheta(ExpDeg[i])) < 1e-9,
      Fmt(ThetaToKneeDeg(Tr[i].Theta[0])));
    Check(Format('trial %d omega0 = central difference', [i + 1]),
      Abs(Tr[i].Omega0 - (KneeDegToTheta(NextDeg[i]) - KneeDegToTheta(PrevDeg[i])) /
        (NextT[i] - PrevT[i])) < 1e-9, Fmt(Tr[i].Omega0));
    Check(Format('trial %d has 214 samples', [i + 1]),
      Length(Tr[i].T) = 214, IntToStr(Length(Tr[i].T)));
    Mono := (Tr[i].Step[0] = 0) and (Tr[i].T[0] = 0);
    for k := 0 to High(Tr[i].T) do
    begin
      if Tr[i].Step[k] <> Round(Tr[i].T[k] / SIM_H) then Mono := False;
      if (k > 0) and (Tr[i].Step[k] <= Tr[i].Step[k - 1]) then Mono := False;
    end;
    Check(Format('trial %d steps consistent and increasing', [i + 1]), Mono);
  end;
  Check('trial 1 last T = 9.984', Abs(Tr[0].T[High(Tr[0].T)] - 9.984) < 1e-9,
    Fmt(Tr[0].T[High(Tr[0].T)]));
  Check('trial 1 last step = 9984', Tr[0].Step[High(Tr[0].Step)] = 9984,
    IntToStr(Tr[0].Step[High(Tr[0].Step)]));

  { Robustness: trailing blank line, mixed whitespace, comma locale }
  SL := TStringList.Create;
  try
    SL.LoadFromFile(DataFile);
    for k := 0 to SL.Count - 1 do
    begin
      Line := StringReplace(SL[k], #9, '  ', [rfReplaceAll]);
      SL[k] := ' ' + Line + #9;
    end;
    SL.Add('');
    TmpFile := GetTempFileName('', 'kneetest');
    SL.SaveToFile(TmpFile);
  finally
    SL.Free;
  end;
  DefaultFormatSettings.DecimalSeparator := ',';
  try
    Ok := LoadKneeData(TmpFile, Tr, Err);
  finally
    DefaultFormatSettings.DecimalSeparator := '.';
    DeleteFile(TmpFile);
  end;
  Check('loads with blank line, odd whitespace, comma locale',
    Ok and (Length(Tr) = 3), Err);
  if Ok and (Length(Tr) = 3) then
    Check('robust load gives same theta0',
      Abs(Tr[0].Theta[0] - KneeDegToTheta(15.81832)) < 1e-9);

  Ok := LoadKneeData('/nonexistent/file.dat', Tr, Err);
  Check('missing file fails with message', (not Ok) and (Err <> ''));
end;

function RelErr(A, B: Double): Double;
begin
  Result := Abs(A - B) / Max(Abs(B), 1e-12);
end;

{ Integrate N steps from (Th0, 0) and return the final state }
function IntegrateFrom(Th0: Double; const P: TParams; const B: TBody;
                       WithSens: Boolean; N: Integer): TState;
var
  k: Integer;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result[0] := Th0;
  for k := 1 to N do
    RK4Step(Result, P, B, WithSens);
end;

procedure TestModel;
var
  P, Pp, Pm: TParams;
  B: TBody;
  S: TState;
  Wn, Expected, Fd, Delta, ThP, ThM: Double;
  i: Integer;
begin
  WriteLn('--- Model tests ---');
  P := DEFAULT_PARAMS;
  B := DefaultBody;

  Check('inertia = m*l^2/3', Abs(Inertia(B) - B.M * Sqr(B.L) / 3) < 1e-15,
    Fmt(Inertia(B)));

  Expected := P[1] * Exp(-P[2] * (0.3 - PHI1)) - 10.5 * Exp(21.8 * (0.3 - PHI2));
  Check('passive torque at rest velocity',
    Abs(PassiveTorque(0.3, 0, P) - Expected) < 1e-12,
    Fmt(PassiveTorque(0.3, 0, P)) + ' vs ' + Fmt(Expected));
  Check('damping term = -c*omega',
    Abs(PassiveTorque(0.3, 2, P) - PassiveTorque(0.3, 0, P) + 2 * P[0]) < 1e-12);

  { Small-angle free pendulum: theta(t) = theta0*cos(wn*t), wn^2 = 3g/(2l) }
  FillChar(Pp, SizeOf(Pp), 0);
  S := IntegrateFrom(0.05, Pp, B, False, 500);
  Wn := Sqrt(3 * G_ACC / (2 * B.L));
  Check('small-angle pendulum matches 0.05*cos(wn*0.5)',
    Abs(S[0] - 0.05 * Cos(Wn * 0.5)) < 1e-4,
    Fmt(S[0]) + ' vs ' + Fmt(0.05 * Cos(Wn * 0.5)));

  { Sensitivities vs central finite differences of theta(2 s) }
  ThP := KneeDegToTheta(6.9);
  S := IntegrateFrom(ThP, P, B, True, 2000);
  for i := 0 to NPAR - 1 do
  begin
    Delta := 1e-6 * P[i];
    Pp := P; Pp[i] := P[i] + Delta;
    Pm := P; Pm[i] := P[i] - Delta;
    ThM := IntegrateFrom(ThP, Pp, B, False, 2000)[0];
    Fd := (ThM - IntegrateFrom(ThP, Pm, B, False, 2000)[0]) / (2 * Delta);
    Check('sensitivity d(theta)/d' + PARAM_NAMES[i] + ' matches finite diff',
      (Abs(Fd) > 1e-8) and (RelErr(S[2 + i], Fd) < 1e-4),
      'analytic ' + Fmt(S[2 + i]) + ' numeric ' + Fmt(Fd));
  end;
end;

procedure CheckGradientAt(const Tr: TTrial; const P: TParams; const B: TBody;
                          const Tag: string);
var
  R: TSimResult;
  Gn: TParams;
  i: Integer;
begin
  R := SimulateTrial(Tr, P, B, True);
  Gn := NumericGradient(Tr, P, B);
  Check('simulation ok at ' + Tag, R.Ok);
  for i := 0 to NPAR - 1 do
    WriteLn(Format('  %-3s analytic=%.6e numeric=%.6e relerr=%.2e',
      [PARAM_NAMES[i], R.Grad[i], Gn[i], RelErr(R.Grad[i], Gn[i])]));
  for i := 0 to NPAR - 1 do
    Check('dJ/d' + PARAM_NAMES[i] + ' analytic = numeric at ' + Tag,
      (Abs(Gn[i]) > 1e-12) and (RelErr(R.Grad[i], Gn[i]) < 1e-4),
      'analytic ' + Fmt(R.Grad[i]) + ' numeric ' + Fmt(Gn[i]));
end;

procedure TestObjective(const DataFile: string);
const
  OtherP: TParams = (0.3, 2.5, 1.5);
  HugeK1: TParams = (10, 1e300, 5.9);
var
  Tr: TTrialArray;
  Syn: TTrial;
  Err: string;
  B: TBody;
  R: TSimResult;
  i: Integer;
  Small, Raised: Boolean;
begin
  WriteLn('--- Objective tests ---');
  if not LoadKneeData(DataFile, Tr, Err) then
  begin
    Check('objective tests: data loads', False, Err);
    Exit;
  end;
  B := DefaultBody;

  CheckGradientAt(Tr[0], DEFAULT_PARAMS, B, 'defaults');
  CheckGradientAt(Tr[0], OtherP, B, '(0.3,2.5,1.5)');

  { Self-consistency: data generated by the model itself gives J = 0 }
  R := SimulateTrial(Tr[0], DEFAULT_PARAMS, B, False);
  Check('model output has one value per sample',
    Length(R.ModelTheta) = Length(Tr[0].T));
  Syn := Tr[0];
  Syn.Theta := Copy(R.ModelTheta);
  R := SimulateTrial(Syn, DEFAULT_PARAMS, B, True);
  Small := True;
  for i := 0 to NPAR - 1 do
    if Abs(R.Grad[i]) >= 1e-12 then Small := False;
  Check('J = 0 on self-generated data', R.Ok and (R.J < 1e-20), Fmt(R.J));
  Check('gradient = 0 on self-generated data', Small);

  { Overflow guard }
  Raised := False;
  try
    R := SimulateTrial(Tr[0], HugeK1, B, True);
  except
    Raised := True;
  end;
  Check('k1 = 1e300 (torque overflow) does not raise', not Raised);
  Check('k1 = 1e300 reported as not ok', (not Raised) and (not R.Ok));
end;

procedure TestOptimizer(const DataFile: string);
const
  TrueP: TParams = (0.2, 2.0, 1.0);
  StartP: TParams = (0.25, 1.6, 1.3);
var
  Tr: TTrialArray;
  Syn: TTrial;
  Err, S: string;
  B: TBody;
  P, PBefore, PGood, PLast, Mu0: TParams;
  R: TSimResult;
  St: TOptStatus;
  PrevJ, J0: Double;
  i, K: Integer;
  Same, Close: Boolean;
begin
  WriteLn('--- Optimizer tests ---');
  if not LoadKneeData(DataFile, Tr, Err) then
  begin
    Check('optimizer tests: data loads', False, Err);
    Exit;
  end;
  B := DefaultBody;

  Check('mu(k=0) = mu0', Abs(MuAt(1, 100, 0) - 1) < 1e-15);
  Check('mu(k=tau) = mu0/2', Abs(MuAt(1, 100, 100) - 0.5) < 1e-15);

  { Divergence: a huge step must be detected and leave P unchanged }
  P := DEFAULT_PARAMS;
  Mu0 := SuggestMu0(Tr[0], P, B, DEFAULT_ALPHA);
  for i := 0 to NPAR - 1 do Mu0[i] := Mu0[i] * 1e6;
  PrevJ := Infinity;
  St := osOk;
  Same := False;
  PGood := P;                 // the point whose J was last accepted
  PLast := P;
  for K := 0 to 1 do
  begin
    PBefore := P;
    St := OptimizeStep(Tr[0], P, PLast, B, Mu0, DEFAULT_TAU, K, PrevJ, R);
    if St = osDiverged then
    begin
      Same := CompareMem(@P, @PGood, SizeOf(P));
      Break;
    end;
    PGood := PBefore;         // PBefore produced the accepted J = R.J
    PrevJ := R.J;
  end;
  Check('huge mu0 reported as diverged', St = osDiverged);
  Check('divergence restores the last good parameters', Same);
  if St = osDiverged then
    Check('restored parameters simulate fine',
      SimulateTrial(Tr[0], P, B, False).Ok);

  { Synthetic recovery: data generated with TrueP }
  Syn := Tr[0];
  Syn.Theta := Copy(SimulateTrial(Tr[0], TrueP, B, False).ModelTheta);
  P := StartP;
  PLast := P;
  Mu0 := SuggestMu0(Syn, P, B, DEFAULT_ALPHA);
  PrevJ := Infinity;
  J0 := SimulateTrial(Syn, P, B, False).J;
  K := 0;
  St := osOk;
  while K < 5000 do
  begin
    St := OptimizeStep(Syn, P, PLast, B, Mu0, DEFAULT_TAU, K, PrevJ, R);
    if St = osDiverged then Break;
    PrevJ := R.J;
    Inc(K);
    if R.J < 1e-12 then Break;
  end;
  R := SimulateTrial(Syn, P, B, False);
  Close := True;
  S := '';
  for i := 0 to NPAR - 1 do
  begin
    S := S + Format(' %s=%.5g', [PARAM_NAMES[i], P[i]]);
    if Abs(P[i] - TrueP[i]) / TrueP[i] >= 0.05 then
      Close := False;
  end;
  WriteLn(Format('  recovery: %d iterations, J0=%.4g, J=%.4g,%s',
    [K, J0, R.J, S]));
  Check('recovery did not diverge', St = osOk);
  Check('recovery reduces J by 1000x', R.J < 1e-3 * J0,
    Format('J0=%.4g J=%.4g', [J0, R.J]));
  Check('recovered parameters within 5% of truth', Close, S);
end;

procedure TestParamsFile;
const
  P0: TParams = (0.123456789012345, 2.5e-3, 1.0 / 3);
var
  P, P1: TParams;
  B, B1: TBody;
  Err: string;
  Ok: Boolean;
begin
  WriteLn('--- Params file tests ---');
  B.M := 1.9321; B.L := 0.5171;
  P1 := DEFAULT_PARAMS; B1 := DefaultBody;
  Ok := ParseParamsText(FormatParamsText(P0, B), P1, B1, Err);
  Check('params round-trip exactly', Ok and CompareMem(@P1, @P0, SizeOf(P0))
    and (B1.M = B.M) and (B1.L = B.L), Err);

  P := DEFAULT_PARAMS; B1 := DefaultBody;
  Ok := ParseParamsText('k2=7.5', P, B1, Err);
  Check('partial file changes only k2', Ok and (P[2] = 7.5) and
    (P[0] = DEFAULT_PARAMS[0]) and (P[1] = DEFAULT_PARAMS[1]) and
    (B1.L = DefaultBody.L), Err);

  P := DEFAULT_PARAMS;
  Ok := ParseParamsText('k1=abc', P, B1, Err);
  Check('garbage value rejected, names key, P unchanged',
    (not Ok) and (Pos('k1', Err) > 0) and
    CompareMem(@P, @DEFAULT_PARAMS, SizeOf(P)), Err);
end;

{ Runs the same loop as the UI (same stop rules) and reports the result }
procedure TestRealData(const DataFile: string);
var
  Tr: TTrialArray;
  Err, S: string;
  B: TBody;
  P, PLast, Mu0: TParams;
  R: TSimResult;
  PrevJ, J0: Double;
  t, i, K, Stall: Integer;
  St: TOptStatus;
begin
  WriteLn('--- Real data (info) ---');
  if not LoadKneeData(DataFile, Tr, Err) then
  begin
    Check('real data loads', False, Err);
    Exit;
  end;
  B := DefaultBody;
  for t := 0 to High(Tr) do
  begin
    P := DEFAULT_PARAMS;
    PLast := P;
    Mu0 := SuggestMu0(Tr[t], P, B, DEFAULT_ALPHA);
    J0 := SimulateTrial(Tr[t], P, B, False).J;
    PrevJ := Infinity;
    K := 0;
    Stall := 0;
    St := osOk;
    while K < 2000 do
    begin
      St := OptimizeStep(Tr[t], P, PLast, B, Mu0, DEFAULT_TAU, K, PrevJ, R);
      if St = osDiverged then Break;
      if (PrevJ < Infinity) and (Abs(R.J - PrevJ) / PrevJ < 1e-6) then
        Inc(Stall)
      else
        Stall := 0;
      PrevJ := R.J;
      Inc(K);
      if Stall >= 20 then Break;
    end;
    R := SimulateTrial(Tr[t], P, B, False);
    S := '';
    for i := 0 to NPAR - 1 do
      S := S + Format(' %s=%.5g', [PARAM_NAMES[i], P[i]]);
    WriteLn(Format('  trial %d: %d iterations, J0=%.5g, J=%.5g, RMS=%.3f deg,%s%s',
      [t + 1, K, J0, R.J, R.RMSdeg, S, BoolToStr(St = osDiverged, ' DIVERGED', '')]));
    Check(Format('trial %d J decreased without divergence', [t + 1]),
      (St = osOk) and R.Ok and (R.J < J0));
  end;
end;

function RunSelfTest(const DataFile: string): Integer;
begin
  FailCount := 0;
  TestParamsFile;
  TestKneeData(DataFile);
  TestModel;
  TestObjective(DataFile);
  TestOptimizer(DataFile);
  TestRealData(DataFile);
  WriteLn(Format('=== %d failure(s) ===', [FailCount]));
  Result := FailCount;
end;

{ ===== EXPORT (report experiments) ===== }

type
  TDoubleArray = array of Double;
  TSensArray = array[0..NPAR - 1] of TDoubleArray;
  TRunInfo = record
    P: TParams;
    K: Integer;
    Status: TOptStatus;
    J0, J: Double;
    RMS: Double;
  end;

function F(X: Double): string;
begin
  Result := FloatToStrF(X, ffGeneral, 10, 0, DotFormat);
end;

{ The identification loop with the UI's stop rules; writes k,J,RMS,c,k1,k2 }
function RunIdentification(const Tr: TTrial; const P0: TParams; const B: TBody;
  Alpha, Tau: Double; MaxIt: Integer; const HistFile: string): TRunInfo;
var
  P, PLast, Mu0: TParams;
  R: TSimResult;
  PrevJ: Double;
  Stall: Integer;
  SL: TStringList;
begin
  P := P0;
  PLast := P;
  Mu0 := SuggestMu0(Tr, P, B, Alpha);
  Result.J0 := SimulateTrial(Tr, P, B, False).J;
  PrevJ := Infinity;
  Stall := 0;
  Result.K := 0;
  Result.Status := osOk;
  SL := TStringList.Create;
  try
    SL.Add('k,J,RMS_deg,c,k1,k2');
    while Result.K < MaxIt do
    begin
      Result.Status := OptimizeStep(Tr, P, PLast, B, Mu0, Tau, Result.K, PrevJ, R);
      if Result.Status = osDiverged then Break;
      SL.Add(Format('%d,%s,%s,%s,%s,%s', [Result.K, F(R.J), F(R.RMSdeg),
        F(P[0]), F(P[1]), F(P[2])]));
      if (PrevJ < Infinity) and (Abs(R.J - PrevJ) / PrevJ < 1e-6) then
        Inc(Stall)
      else
        Stall := 0;
      PrevJ := R.J;
      Inc(Result.K);
      if Stall >= 20 then Break;
    end;
    if HistFile <> '' then SL.SaveToFile(HistFile);
  finally
    SL.Free;
  end;
  Result.P := P;
  R := SimulateTrial(Tr, P, B, False);
  Result.J := R.J;
  Result.RMS := R.RMSdeg;
end;

procedure WriteFit(const Tr: TTrial; const PInit, PFinal: TParams;
  const B: TBody; const FileName: string);
var
  R0, R1: TSimResult;
  SL: TStringList;
  k: Integer;
begin
  R0 := SimulateTrial(Tr, PInit, B, False);
  R1 := SimulateTrial(Tr, PFinal, B, False);
  SL := TStringList.Create;
  try
    SL.Add('t,measured_deg,initial_deg,final_deg,torque_final_Nm');
    for k := 0 to High(Tr.T) do
      SL.Add(Format('%s,%s,%s,%s,%s', [F(Tr.T[k]),
        F(ThetaToKneeDeg(Tr.Theta[k])),
        F(IfThen(R0.Ok, ThetaToKneeDeg(R0.ModelTheta[k]), NaN)),
        F(IfThen(R1.Ok, ThetaToKneeDeg(R1.ModelTheta[k]), NaN)),
        F(IfThen(R1.Ok, R1.Torque[k], NaN))]));
    SL.SaveToFile(FileName);
  finally
    SL.Free;
  end;
end;

{ Sensitivities s_i(t_k) at every sample of a trial }
procedure SampleSens(const Tr: TTrial; const P: TParams; const B: TBody;
  out Th: TDoubleArray; out Sens: TSensArray);
var
  S: TState;
  k, i, StepNo: Integer;
begin
  SetLength(Th, Length(Tr.T));
  for i := 0 to NPAR - 1 do SetLength(Sens[i], Length(Tr.T));
  FillChar(S, SizeOf(S), 0);
  S[0] := Tr.Theta[0];
  S[1] := Tr.Omega0;
  StepNo := 0;
  for k := 0 to High(Tr.T) do
  begin
    while StepNo < Tr.Step[k] do
    begin
      RK4Step(S, P, B, True);
      Inc(StepNo);
    end;
    Th[k] := S[0];
    for i := 0 to NPAR - 1 do Sens[i][k] := S[2 + i];
  end;
end;

{ The same release, but started at the hold point (the old rule): step back
  from the trial's first sample while the angle still rises by more than
  0.2 deg per sample, then take 10 s at rest (omega0 = 0). RecT/RecDeg are
  the whole recording. Used only to compare the two start rules. }
function HoldTrial(const Tr: TTrial; const RecT, RecDeg: TDoubleArray): TTrial;
var
  j, k, N: Integer;
begin
  j := 0;
  while (j < High(RecT)) and (RecT[j] < Tr.StartTime - 1e-9) do Inc(j);
  Dec(j);
  while (j > 0) and (RecDeg[j] - RecDeg[j - 1] > 0.2) do Dec(j);
  N := 0;
  while (j + N <= High(RecT)) and (RecT[j + N] - RecT[j] <= 10 + 1e-9) do Inc(N);
  Result.StartTime := RecT[j];
  Result.Omega0 := 0;
  SetLength(Result.T, N);
  SetLength(Result.Theta, N);
  SetLength(Result.Step, N);
  for k := 0 to N - 1 do
  begin
    Result.Step[k] := Round((RecT[j + k] - RecT[j]) / SIM_H);
    Result.T[k] := Result.Step[k] * SIM_H;
    Result.Theta[k] := KneeDegToTheta(RecDeg[j + k]);
  end;
end;

function RunExport(const DataFile, OutDir: string): Integer;
const
  OtherP: TParams = (0.3, 2.5, 1.5);
  TrueP: TParams = (0.2, 2.0, 1.0);
  StartP: TParams = (0.25, 1.6, 1.3);
  LastYearP: TParams = (10, 6.1, 5.9);   // the old default guess
  Alphas: array[0..1] of Double = (0.5, 0.05);
  Guesses: array[0..3] of TParams = ((10, 6.1, 5.9), (0.5, 1, 0.5),
                                     (0.2, 2, 1), (1, 3, 2));
  StepSizes: array[0..6] of Double = (0.05, 0.025, 0.01, 0.005, 0.002,
                                      0.001, 0.0005);
var
  Tr: TTrialArray;
  Syn, Hd: TTrial;
  RecT, RecDeg: TDoubleArray;
  Good: array of TParams;
  Err, Dir: string;
  B: TBody;
  SL, Sum, Raw: TStringList;
  R: TSimResult;
  Gn: TParams;
  Info: TRunInfo;
  Th: TDoubleArray;
  Sens: TSensArray;
  Fim: array[0..NPAR - 1, 0..NPAR - 1] of Double;
  S, SRef: TState;
  i, j, k, t, g, n, nRef: Integer;
  h, MaxErr, Tm: Double;
  Blew: Boolean;
  Pt: TParams;
  Line: string;
  Parts: TStringList;
  FmtDot: TFormatSettings;

  procedure Note(const Msg: string);
  begin
    WriteLn(Msg);
    Sum.Add(Msg);
  end;

begin
  Result := 1;
  SetExceptionMask([exInvalidOp, exDenormalized, exZeroDivide, exOverflow,
                    exUnderflow, exPrecision]);
  Dir := IncludeTrailingPathDelimiter(OutDir);
  ForceDirectories(Dir);
  if not LoadKneeData(DataFile, Tr, Err) then
  begin
    WriteLn('load failed: ', Err);
    Exit;
  end;
  B := DefaultBody;
  Sum := TStringList.Create;
  SL := TStringList.Create;
  try
    Note(Format('Body: m=%s kg, l=%s m, I=%s kg m^2; fixed k3=%s k4=%s phi1=-10 phi2=75 deg',
      [F(B.M), F(B.L), F(Inertia(B)), F(K3_FIXED), F(K4_FIXED)]));

    { 1. Recording and trials }
    Raw := TStringList.Create;
    Parts := TStringList.Create;
    try
      Raw.LoadFromFile(DataFile);
      FmtDot := DefaultFormatSettings;
      FmtDot.DecimalSeparator := '.';
      SL.Clear;
      SL.Add('t,knee_deg');
      Parts.Delimiter := ' ';
      for k := 0 to Raw.Count - 1 do
      begin
        Line := Trim(StringReplace(Raw[k], #9, ' ', [rfReplaceAll]));
        if Line = '' then Continue;
        Parts.DelimitedText := Line;
        SL.Add(Parts[0] + ',' + Parts[1]);
        SetLength(RecT, Length(RecT) + 1);
        SetLength(RecDeg, Length(RecDeg) + 1);
        RecT[High(RecT)] := StrToFloat(Parts[0], FmtDot);
        RecDeg[High(RecDeg)] := StrToFloat(Parts[1], FmtDot);
      end;
      SL.SaveToFile(Dir + 'recording.csv');
    finally
      Parts.Free;
      Raw.Free;
    end;
    SL.Clear;
    SL.Add('trial,start_s,end_s,samples,theta0_knee_deg,omega0_rad_s,hold_s,hold_knee_deg');
    for t := 0 to High(Tr) do
    begin
      Hd := HoldTrial(Tr[t], RecT, RecDeg);
      SL.Add(Format('%d,%s,%s,%d,%s,%s,%s,%s', [t + 1, F(Tr[t].StartTime),
        F(Tr[t].StartTime + Tr[t].T[High(Tr[t].T)]), Length(Tr[t].T),
        F(ThetaToKneeDeg(Tr[t].Theta[0])), F(Tr[t].Omega0), F(Hd.StartTime),
        F(ThetaToKneeDeg(Hd.Theta[0]))]));
    end;
    SL.SaveToFile(Dir + 'trials.csv');

    { 2. Gradient check }
    SL.Clear;
    SL.Add('point,param,analytic,numeric,relerr');
    for g := 0 to 1 do
    begin
      if g = 0 then Pt := DEFAULT_PARAMS else Pt := OtherP;
      R := SimulateTrial(Tr[0], Pt, B, True);
      Gn := NumericGradient(Tr[0], Pt, B);
      for i := 0 to NPAR - 1 do
        SL.Add(Format('"(%s, %s, %s)",%s,%s,%s,%s', [F(Pt[0]), F(Pt[1]), F(Pt[2]),
          PARAM_NAMES[i], F(R.Grad[i]), F(Gn[i]),
          F(Abs(R.Grad[i] - Gn[i]) / Max(Abs(Gn[i]), 1e-300))]));
    end;
    SL.SaveToFile(Dir + 'gradcheck.csv');

    { 3. Sensitivities along trial 1 at the initial guess }
    SampleSens(Tr[0], DEFAULT_PARAMS, B, Th, Sens);
    SL.Clear;
    SL.Add('t,model_knee_deg,s_c,s_k1,s_k2');
    for k := 0 to High(Th) do
      SL.Add(Format('%s,%s,%s,%s,%s', [F(Tr[0].T[k]), F(ThetaToKneeDeg(Th[k])),
        F(Sens[0][k]), F(Sens[1][k]), F(Sens[2][k])]));
    SL.SaveToFile(Dir + 'sensitivity.csv');

    { 4. Step-size accuracy: trial 1 start state, initial-guess parameters }
    nRef := Round(10 / 0.0001);
    SL.Clear;
    SL.Add('h,max_err_deg,stable');
    for j := 0 to High(StepSizes) do
    begin
      h := StepSizes[j];
      FillChar(S, SizeOf(S), 0);
      S[0] := Tr[0].Theta[0];  S[1] := Tr[0].Omega0;
      FillChar(SRef, SizeOf(SRef), 0);
      SRef[0] := Tr[0].Theta[0];  SRef[1] := Tr[0].Omega0;
      MaxErr := 0;
      Blew := False;
      n := Round(10 / h);
      for k := 1 to n do
      begin
        RK4StepH(S, DEFAULT_PARAMS, B, False, h);
        for i := 1 to Round(h / 0.0001) do
          RK4StepH(SRef, DEFAULT_PARAMS, B, False, 0.0001);
        if IsNan(S[0]) or IsInfinite(S[0]) or (Abs(S[0]) > 100) then
        begin
          Blew := True;
          Break;
        end;
        MaxErr := Max(MaxErr, Abs(S[0] - SRef[0]) * 180 / Pi);
      end;
      if Blew then
        SL.Add(Format('%s,NaN,0', [F(h)]))
      else
        SL.Add(Format('%s,%s,1', [F(h), F(MaxErr)]));
      Note(Format('step h=%s: %s', [F(h),
        BoolToStr(Blew, 'UNSTABLE', 'max error ' + F(MaxErr) + ' deg')]));
    end;
    SL.SaveToFile(Dir + 'stepsize.csv');
    { first 1 s traces at h=0.05 and 0.001 }
    SL.Clear;
    SL.Add('t,h0p001_deg,h0p05_deg');
    FillChar(S, SizeOf(S), 0); S[0] := Tr[0].Theta[0]; S[1] := Tr[0].Omega0;
    FillChar(SRef, SizeOf(SRef), 0); SRef[0] := Tr[0].Theta[0]; SRef[1] := Tr[0].Omega0;
    SL.Add(Format('0,%s,%s', [F(ThetaToKneeDeg(SRef[0])), F(ThetaToKneeDeg(S[0]))]));
    for k := 1 to 10 do
    begin
      RK4StepH(S, DEFAULT_PARAMS, B, False, 0.05);
      for i := 1 to 50 do RK4StepH(SRef, DEFAULT_PARAMS, B, False, 0.001);
      Tm := k * 0.05;
      SL.Add(Format('%s,%s,%s', [F(Tm), F(ThetaToKneeDeg(SRef[0])),
        F(ThetaToKneeDeg(S[0]))]));
    end;
    SL.SaveToFile(Dir + 'stepsize_trace.csv');

    { 5. Synthetic recovery }
    Syn := Tr[0];
    Syn.Theta := Copy(SimulateTrial(Tr[0], TrueP, B, False).ModelTheta);
    Info := RunIdentification(Syn, StartP, B, DEFAULT_ALPHA, DEFAULT_TAU, 5000,
      Dir + 'recovery_history.csv');
    Note(Format('recovery: %d it, J0=%s J=%s P=(%s, %s, %s)', [Info.K,
      F(Info.J0), F(Info.J), F(Info.P[0]), F(Info.P[1]), F(Info.P[2])]));

    { 6. Real data, program defaults }
    SL.Clear;
    SL.Add('trial,iterations,status,J0,J,RMS_deg,c,k1,k2');
    for t := 0 to High(Tr) do
    begin
      Info := RunIdentification(Tr[t], DEFAULT_PARAMS, B, DEFAULT_ALPHA,
        DEFAULT_TAU, 2000, Dir + Format('history_trial%d.csv', [t + 1]));
      WriteFit(Tr[t], DEFAULT_PARAMS, Info.P, B, Dir + Format('fit_trial%d.csv', [t + 1]));
      SL.Add(Format('%d,%d,%s,%s,%s,%s,%s,%s,%s', [t + 1, Info.K,
        BoolToStr(Info.Status = osDiverged, 'diverged', 'ok'), F(Info.J0), F(Info.J),
        F(Info.RMS), F(Info.P[0]), F(Info.P[1]), F(Info.P[2])]));
      Note('real ' + SL[SL.Count - 1]);
      if t = 0 then Pt := Info.P;
      SetLength(Good, t + 1);
      Good[t] := Info.P;
    end;
    SL.SaveToFile(Dir + 'real_summary.csv');

    { 7. Correlation of the sensitivities at the trial 1 result }
    SampleSens(Tr[0], Pt, B, Th, Sens);
    for i := 0 to NPAR - 1 do
      for j := 0 to NPAR - 1 do
      begin
        Fim[i, j] := 0;
        for k := 0 to High(Th) do
          Fim[i, j] := Fim[i, j] + Sens[i][k] * Sens[j][k];
      end;
    SL.Clear;
    SL.Add('param,c,k1,k2');
    for i := 0 to NPAR - 1 do
      SL.Add(Format('%s,%s,%s,%s', [PARAM_NAMES[i],
        F(Fim[i, 0] / Sqrt(Fim[i, i] * Fim[0, 0])),
        F(Fim[i, 1] / Sqrt(Fim[i, i] * Fim[1, 1])),
        F(Fim[i, 2] / Sqrt(Fim[i, i] * Fim[2, 2]))]));
    SL.SaveToFile(Dir + 'correlation.csv');
    Note('correlation k1-k2 at trial 1 result: ' +
      F(Fim[1, 2] / Sqrt(Fim[1, 1] * Fim[2, 2])));

    { 8. Initial-guess study, trial 1 }
    SL.Clear;
    SL.Add('c0,k1_0,k2_0,iterations,status,J0,J,RMS_deg,c,k1,k2');
    for g := 0 to High(Guesses) do
    begin
      Info := RunIdentification(Tr[0], Guesses[g], B, DEFAULT_ALPHA, DEFAULT_TAU,
        2000, '');
      SL.Add(Format('%s,%s,%s,%d,%s,%s,%s,%s,%s,%s,%s', [F(Guesses[g][0]),
        F(Guesses[g][1]), F(Guesses[g][2]), Info.K,
        BoolToStr(Info.Status = osDiverged, 'diverged', 'ok'), F(Info.J0),
        F(Info.J), F(Info.RMS), F(Info.P[0]), F(Info.P[1]), F(Info.P[2])]));
      Note('guess ' + SL[SL.Count - 1]);
    end;
    SL.SaveToFile(Dir + 'initial_guess.csv');

    { 9. Step-size factor alpha x initial guess, all trials }
    SL.Clear;
    SL.Add('guess,alpha,trial,iterations,status,RMS_deg,c,k1,k2');
    for g := 0 to 1 do
      for j := 0 to High(Alphas) do
        for t := 0 to High(Tr) do
        begin
          if g = 0 then Pt := LastYearP else Pt := DEFAULT_PARAMS;
          Info := RunIdentification(Tr[t], Pt, B, Alphas[j], DEFAULT_TAU, 2000, '');
          SL.Add(Format('"(%s, %s, %s)",%s,%d,%d,%s,%s,%s,%s,%s', [F(Pt[0]), F(Pt[1]),
            F(Pt[2]), F(Alphas[j]), t + 1, Info.K,
            BoolToStr(Info.Status = osDiverged, 'diverged', 'ok'), F(Info.RMS),
            F(Info.P[0]), F(Info.P[1]), F(Info.P[2])]));
          Note('alpha ' + SL[SL.Count - 1]);
        end;
    SL.SaveToFile(Dir + 'alpha_study.csv');

    { 10. Old rule for comparison: start at the hold point from rest, with
      last year's guess and alpha = 0.5 }
    SL.Clear;
    SL.Add('trial,start_s,iterations,status,J0,J,RMS_deg,c,k1,k2');
    for t := 0 to High(Tr) do
    begin
      Hd := HoldTrial(Tr[t], RecT, RecDeg);
      Info := RunIdentification(Hd, LastYearP, B, 0.5, DEFAULT_TAU, 2000,
        Dir + Format('history_hold_trial%d.csv', [t + 1]));
      WriteFit(Hd, LastYearP, Info.P, B, Dir + Format('fit_hold_trial%d.csv', [t + 1]));
      { the parameters identified with the 15 deg start, released from rest
        at the hold point }
      WriteFit(Hd, Good[t], Good[t], B, Dir + Format('release_trial%d.csv', [t + 1]));
      SL.Add(Format('%d,%s,%d,%s,%s,%s,%s,%s,%s,%s', [t + 1, F(Hd.StartTime),
        Info.K, BoolToStr(Info.Status = osDiverged, 'diverged', 'ok'),
        F(Info.J0), F(Info.J), F(Info.RMS), F(Info.P[0]), F(Info.P[1]), F(Info.P[2])]));
      Note('hold ' + SL[SL.Count - 1]);
      if t = 0 then
      begin
        { correlation of the sensitivities at the hold-start result }
        SampleSens(Hd, Info.P, B, Th, Sens);
        for i := 0 to NPAR - 1 do
          for j := 0 to NPAR - 1 do
          begin
            Fim[i, j] := 0;
            for k := 0 to High(Th) do
              Fim[i, j] := Fim[i, j] + Sens[i][k] * Sens[j][k];
          end;
        Note(Format('hold correlation trial 1: c-k1=%s c-k2=%s k1-k2=%s', [
          F(Fim[0, 1] / Sqrt(Fim[0, 0] * Fim[1, 1])),
          F(Fim[0, 2] / Sqrt(Fim[0, 0] * Fim[2, 2])),
          F(Fim[1, 2] / Sqrt(Fim[1, 1] * Fim[2, 2]))]));
      end;
    end;
    SL.SaveToFile(Dir + 'hold_summary.csv');

    Sum.SaveToFile(Dir + 'summary.txt');
    Result := 0;
  finally
    SL.Free;
    Sum.Free;
  end;
end;

{ ===== UI ===== }

const
  CONVERGE_TOL = 1e-6;      // relative change of J counted as "stalled"
  CONVERGE_COUNT = 20;      // stalled iterations in a row to stop

function FmtNum(X: Double): string;
begin
  Result := FloatToStrF(X, ffGeneral, 8, 0, DotFormat);
end;

{ Reads a strictly positive number from an edit; shows a message on error }
function ReadPositive(Ed: TEdit; const Name: string; out V: Double): Boolean;
begin
  Result := TryStrToFloat(Trim(Ed.Text), V, DotFormat) and (V > 0) and
            not IsNan(V) and not IsInfinite(V);
  if not Result then
  begin
    ShowMessage('Invalid value in ' + Name + ' (must be a positive number)');
    if Ed.CanFocus then Ed.SetFocus;
  end;
end;

function ReadPositiveInt(Ed: TEdit; const Name: string; out V: Integer): Boolean;
begin
  Result := TryStrToInt(Trim(Ed.Text), V) and (V > 0);
  if not Result then
  begin
    ShowMessage('Invalid value in ' + Name + ' (must be a positive integer)');
    if Ed.CanFocus then Ed.SetFocus;
  end;
end;

procedure TForm1.FormCreate(Sender: TObject);
begin
  DefaultFormatSettings.DecimalSeparator := '.';
  ShowParams(DEFAULT_PARAMS, DefaultBody);
  ShowMu0(DEFAULT_PARAMS);   // placeholder until data is loaded
  edMuC.Text := ''; edMuK1.Text := ''; edMuK2.Text := '';
  edTau.Text := FmtNum(DEFAULT_TAU);
  edMaxIter.Text := '2000';
  edPerTick.Text := '10';
  sgGrad.Cells[0, 0] := 'Parameter';
  sgGrad.Cells[1, 0] := 'Analytic dJ/dp';
  sgGrad.Cells[2, 0] := 'Numeric dJ/dp';
  sgGrad.Cells[3, 0] := 'Rel. error';
  btnSimulate.Enabled := False;
  btnStart.Enabled := False;
  btnCheckGrad.Enabled := False;
  FCamX := -3; FCamY := 1; FCamZ := -25;
  edCamX.Text := FmtNum(FCamX);
  edCamY.Text := FmtNum(FCamY);
  edCamZ.Text := FmtNum(FCamZ);
  FModelDeg := KneeDegToTheta(73) * 180 / Pi;  // resting pose until data
  FMeasDeg := FModelDeg;
  FShowMeas := False;
  try
    FGL := TOpenGLControl.Create(Self);
    FGL.Parent := gbView;
    FGL.Align := alClient;
    FGL.OnPaint := @GLPaint;
  except
    on E: Exception do
    begin
      FGL := nil;
      FGLFailed := True;
      ShowMessage('Could not create OpenGL view - 3D view disabled (' +
        E.Message + ')');
    end;
  end;
  dlgOpen.InitialDir := ExtractFilePath(ExpandFileName(
    ExtractFilePath(Application.ExeName) + '..' + PathDelim));
  { Optional start-up arguments: --open DATAFILE [--recall PARAMSFILE] }
  if (ParamStr(1) = '--open') and LoadDataFile(ParamStr(2)) then
  begin
    if ParamStr(3) = '--recall' then RecallFile(ParamStr(4));
    DoSimulate;
  end;
end;

procedure TForm1.FormDestroy(Sender: TObject);
begin
  tmrOpt.Enabled := False;
  tmrPlay.Enabled := False;
  if FQuad <> nil then gluDeleteQuadric(FQuad);
end;

function TForm1.CurrentTrial: Integer;
begin
  Result := cbTrial.ItemIndex;
  if (Result < 0) or (Result > High(FTrials)) then Result := 0;
end;

procedure TForm1.ShowParams(const P: TParams; const B: TBody);
begin
  edC.Text := FmtNum(P[0]);
  edK1.Text := FmtNum(P[1]);
  edK2.Text := FmtNum(P[2]);
  edMass.Text := FmtNum(B.M);
  edLength.Text := FmtNum(B.L);
end;

procedure TForm1.ShowMu0(const Mu0: TParams);
begin
  edMuC.Text := FmtNum(Mu0[0]);
  edMuK1.Text := FmtNum(Mu0[1]);
  edMuK2.Text := FmtNum(Mu0[2]);
end;

function TForm1.ReadParamsAndBody(out P: TParams; out B: TBody): Boolean;
begin
  Result := ReadPositive(edC, 'c', P[0]) and ReadPositive(edK1, 'k1', P[1]) and
            ReadPositive(edK2, 'k2', P[2]) and
            ReadPositive(edMass, 'Mass', B.M) and
            ReadPositive(edLength, 'Length', B.L);
end;

function TForm1.ReadInputs(out P, Mu0: TParams; out B: TBody; out Tau: Double;
                           out MaxIter, PerTick: Integer): Boolean;
begin
  Result := ReadParamsAndBody(P, B) and
            ReadPositive(edMuC, 'mu0 of c', Mu0[0]) and
            ReadPositive(edMuK1, 'mu0 of k1', Mu0[1]) and
            ReadPositive(edMuK2, 'mu0 of k2', Mu0[2]) and
            ReadPositive(edTau, 'tau', Tau) and
            ReadPositiveInt(edMaxIter, 'Max iterations', MaxIter) and
            ReadPositiveInt(edPerTick, 'Iterations/tick', PerTick);
end;

procedure TForm1.PlotMeasured;
var
  k: Integer;
begin
  srMeasured.Clear;
  srModel.Clear;
  if Length(FTrials) = 0 then Exit;
  with FTrials[CurrentTrial] do
    for k := 0 to High(T) do
      srMeasured.AddXY(T[k], ThetaToKneeDeg(Theta[k]));
end;

{ Prefill mu0 with the diagonal Gauss-Newton scaling at the current guess }
procedure TForm1.SuggestMuForCurrent;
var
  P: TParams;
  B: TBody;
begin
  if Length(FTrials) = 0 then Exit;
  if not ReadParamsAndBody(P, B) then Exit;
  ShowMu0(SuggestMu0(FTrials[CurrentTrial], P, B, DEFAULT_ALPHA));
end;

procedure TForm1.btnLoadClick(Sender: TObject);
begin
  if dlgOpen.Execute then LoadDataFile(dlgOpen.FileName);
end;

function TForm1.LoadDataFile(const FileName: string): Boolean;
var
  Tr: TTrialArray;
  Err: string;
  i: Integer;
begin
  Result := False;
  if not LoadKneeData(FileName, Tr, Err) then
  begin
    ShowMessage('Could not load data: ' + Err);
    Exit;
  end;
  tmrPlay.Enabled := False;
  FSim := Default(TSimResult);
  FTrials := Tr;
  cbTrial.Items.Clear;
  for i := 0 to High(FTrials) do
    cbTrial.Items.Add(Format('Trial %d', [i + 1]));
  cbTrial.ItemIndex := 0;
  PlotMeasured;
  SuggestMuForCurrent;
  btnSimulate.Enabled := True;
  btnStart.Enabled := True;
  btnCheckGrad.Enabled := True;
  Result := True;
end;

procedure TForm1.cbTrialChange(Sender: TObject);
begin
  tmrPlay.Enabled := False;
  PlotMeasured;
  SuggestMuForCurrent;
end;

procedure TForm1.DoSimulate;
var
  P: TParams;
  B: TBody;
  k: Integer;
begin
  if Length(FTrials) = 0 then Exit;
  if not ReadParamsAndBody(P, B) then Exit;
  FSim := SimulateTrial(FTrials[CurrentTrial], P, B, False);
  srModel.Clear;
  if not FSim.Ok then
  begin
    lblRMS.Caption := 'RMS error: - deg';
    ShowMessage('Simulation became unstable with these parameters.');
    Exit;
  end;
  with FTrials[CurrentTrial] do
    for k := 0 to High(T) do
      srModel.AddXY(T[k], ThetaToKneeDeg(FSim.ModelTheta[k]));
  lblJ.Caption := 'J: ' + FmtNum(FSim.J);
  lblRMS.Caption := Format('RMS error: %.3f deg', [FSim.RMSdeg]);
  StartPlayback;
end;

procedure TForm1.btnSimulateClick(Sender: TObject);
begin
  DoSimulate;
end;

procedure TForm1.SetRunning(Running: Boolean);
begin
  FRunning := Running;
  btnLoad.Enabled := not Running;
  cbTrial.Enabled := not Running;
  btnSimulate.Enabled := not Running;
  btnCheckGrad.Enabled := not Running;
  btnSave.Enabled := not Running;
  btnRecall.Enabled := not Running;
  gbParams.Enabled := not Running;
  gbBody.Enabled := not Running;
  edTau.Enabled := not Running;
  edMaxIter.Enabled := not Running;
  edPerTick.Enabled := not Running;
  if Running then
    btnStart.Caption := 'Stop'
  else
    btnStart.Caption := 'Start Identification';
end;

procedure TForm1.btnStartClick(Sender: TObject);
begin
  if FRunning then
  begin
    FinishRun('Stopped');
    Exit;
  end;
  if Length(FTrials) = 0 then Exit;
  if not ReadInputs(FP, FMu0, FB, FTau, FMaxIter, FPerTick) then Exit;
  tmrPlay.Enabled := False;
  FP0 := FP;
  FLastGood := FP;
  FK := 0;
  FStall := 0;
  FPrevJ := Infinity;
  srJ.Clear;
  srP0.Clear; srP1.Clear; srP2.Clear;
  pcCharts.ActivePage := tsJ;
  SetRunning(True);
  tmrOpt.Enabled := True;
end;

procedure TForm1.tmrOptTimer(Sender: TObject);
var
  R: TSimResult;
  n: Integer;
  Done: Boolean;
begin
  Done := False;
  for n := 1 to FPerTick do
  begin
    if OptimizeStep(FTrials[CurrentTrial], FP, FLastGood, FB, FMu0, FTau, FK, FPrevJ, R)
       = osDiverged then
    begin
      if FK = 0 then
        FinishRun('The initial guess is unstable (simulation fails) - ' +
          'choose different starting values')
      else
        FinishRun('Diverged - reduce mu0. Last good parameters restored');
      Exit;
    end;
    srJ.AddXY(FK, R.J);
    srP0.AddXY(FK, FP[0] / FP0[0]);
    srP1.AddXY(FK, FP[1] / FP0[1]);
    srP2.AddXY(FK, FP[2] / FP0[2]);
    lblIter.Caption := Format('Iteration: %d', [FK + 1]);
    lblJ.Caption := 'J: ' + FmtNum(R.J);
    lblRMS.Caption := Format('RMS error: %.3f deg', [R.RMSdeg]);
    if (FPrevJ < Infinity) and (Abs(R.J - FPrevJ) / Max(FPrevJ, 1e-300) < CONVERGE_TOL) then
      Inc(FStall)
    else
      FStall := 0;
    FPrevJ := R.J;
    Inc(FK);
    if (FK >= FMaxIter) or (FStall >= CONVERGE_COUNT) then
    begin
      Done := True;
      Break;
    end;
  end;
  ShowParams(FP, FB);
  if Length(R.ModelTheta) > 0 then
  begin
    FSim := R;
    UpdateLegPose(High(R.ModelTheta));
  end;
  if Done then
    if FStall >= CONVERGE_COUNT then
      FinishRun('Converged')
    else
      FinishRun('Maximum iterations reached');
end;

procedure TForm1.FinishRun(const Msg: string);
var
  R: TSimResult;
begin
  tmrOpt.Enabled := False;
  SetRunning(False);
  ShowParams(FP, FB);
  R := SimulateTrial(FTrials[CurrentTrial], FP, FB, False);
  if R.Ok then
    ShowMessage(Format('%s: J = %.6g, RMS = %.3f deg, iterations = %d',
      [Msg, R.J, R.RMSdeg, FK]))
  else
    ShowMessage(Msg);
  pcCharts.ActivePage := tsAngle;
  DoSimulate;
end;

procedure TForm1.btnCheckGradClick(Sender: TObject);
var
  P: TParams;
  B: TBody;
  R: TSimResult;
  Gn: TParams;
  i: Integer;
begin
  if Length(FTrials) = 0 then Exit;
  if not ReadParamsAndBody(P, B) then Exit;
  Screen.Cursor := crHourGlass;
  try
    R := SimulateTrial(FTrials[CurrentTrial], P, B, True);
    Gn := NumericGradient(FTrials[CurrentTrial], P, B);
  finally
    Screen.Cursor := crDefault;
  end;
  if not R.Ok then
  begin
    ShowMessage('Simulation became unstable with these parameters.');
    Exit;
  end;
  sgGrad.RowCount := NPAR + 1;
  for i := 0 to NPAR - 1 do
  begin
    sgGrad.Cells[0, i + 1] := PARAM_NAMES[i];
    sgGrad.Cells[1, i + 1] := Format('%.6e', [R.Grad[i]]);
    sgGrad.Cells[2, i + 1] := Format('%.6e', [Gn[i]]);
    sgGrad.Cells[3, i + 1] := Format('%.2e',
      [Abs(R.Grad[i] - Gn[i]) / Max(Abs(Gn[i]), 1e-300)]);
  end;
  pcCharts.ActivePage := tsGrad;
end;

procedure TForm1.btnSaveClick(Sender: TObject);
var
  P: TParams;
  B: TBody;
  SL: TStringList;
begin
  if not ReadParamsAndBody(P, B) then Exit;
  if not dlgParamsSave.Execute then Exit;
  SL := TStringList.Create;
  try
    SL.Text := FormatParamsText(P, B);
    try
      SL.SaveToFile(dlgParamsSave.FileName);
    except
      on E: Exception do
        ShowMessage('Could not save: ' + E.Message);
    end;
  finally
    SL.Free;
  end;
end;

procedure TForm1.btnRecallClick(Sender: TObject);
begin
  if dlgParamsOpen.Execute then RecallFile(dlgParamsOpen.FileName);
end;

procedure TForm1.RecallFile(const FileName: string);
var
  P: TParams;
  B: TBody;
  SL: TStringList;
  Err: string;
begin
  { Start from what is on screen; fall back to defaults if that is invalid }
  if not (TryStrToFloat(edC.Text, P[0], DotFormat) and
          TryStrToFloat(edK1.Text, P[1], DotFormat) and
          TryStrToFloat(edK2.Text, P[2], DotFormat) and
          TryStrToFloat(edMass.Text, B.M, DotFormat) and
          TryStrToFloat(edLength.Text, B.L, DotFormat)) then
  begin
    P := DEFAULT_PARAMS;
    B := DefaultBody;
  end;
  SL := TStringList.Create;
  try
    try
      SL.LoadFromFile(FileName);
    except
      on E: Exception do
      begin
        ShowMessage('Could not read file: ' + E.Message);
        Exit;
      end;
    end;
    if not ParseParamsText(SL.Text, P, B, Err) then
    begin
      ShowMessage('Could not recall parameters: ' + Err);
      Exit;
    end;
  finally
    SL.Free;
  end;
  ShowParams(P, B);
  SuggestMuForCurrent;
end;

{ ===== RENDER ===== }

const
  mat_specular: array[0..3] of GLfloat = (8.0, 8.0, 1.0, 0.0);
  mat_shininess: GLfloat = 40.0;
  light_position: array[0..3] of GLfloat = (120.6, 14.0, 41.0, 10.7);

{ One-time OpenGL state (from last year's knee model) }
procedure TForm1.GLSetup;
begin
  glEnable(GL_DEPTH_TEST);
  glShadeModel(GL_SMOOTH);
  glClearDepth(1.0);
  glDepthFunc(GL_LEQUAL);
  glHint(GL_PERSPECTIVE_CORRECTION_HINT, GL_NICEST);
  FQuad := gluNewQuadric();
  gluQuadricNormals(FQuad, GLU_SMOOTH);
  glMaterialfv(GL_FRONT, GL_SPECULAR, @mat_specular);
  glMaterialfv(GL_BACK, GL_SPECULAR, @mat_specular);
  glMaterialfv(GL_FRONT, GL_SHININESS, @mat_shininess);
  glMaterialfv(GL_BACK, GL_SHININESS, @mat_shininess);
  glLightfv(GL_LIGHT0, GL_POSITION, @light_position);
  glLightfv(GL_LIGHT1, GL_POSITION, @light_position);
  glLightfv(GL_LIGHT2, GL_POSITION, @light_position);
  glLightfv(GL_LIGHT3, GL_SPECULAR, @mat_specular);
  glEnable(GL_LIGHTING);
  glEnable(GL_LIGHT0);
  glEnable(GL_LIGHT1);
  glEnable(GL_LIGHT2);
  glEnable(GL_LIGHT3);
  glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA);
end;

{ Shank (from the knee), ankle and foot, in the knee's frame }
procedure TForm1.DrawShankAndFoot;
begin
  gluSphere(FQuad, 0.6, 20, 20);              // knee
  glRotatef(-90, 0, 1, 0);
  gluCylinder(FQuad, 0.55, 0.4, 5, 32, 32);   // shank
  glTranslatef(0, 0, 5);
  gluSphere(FQuad, 0.5, 20, 20);              // ankle
  glRotatef(90, 0, 1, 0);
  gluCylinder(FQuad, 0.5, 0.15, 1.5, 32, 32); // foot
end;

{ Thigh fixed horizontal; the shank rotates at the knee by theta (deg from
  vertical): 0 = hanging, 90 = extended. The measured shank is drawn as a
  translucent red copy. }
procedure TForm1.GLPaint(Sender: TObject);
begin
  if FGL = nil then Exit;
  if not FGL.MakeCurrent then
  begin
    if not FGLFailed then
    begin
      FGLFailed := True;
      ShowMessage('Could not create OpenGL context - 3D view disabled');
    end;
    Exit;
  end;
  if not FGLInit then
  begin
    GLSetup;
    FGLInit := True;
  end;

  glViewport(0, 0, FGL.Width, FGL.Height);
  glMatrixMode(GL_PROJECTION);
  glLoadIdentity;
  if FGL.Height > 0 then
    gluPerspective(45.0, FGL.Width / FGL.Height, 1, 100.0);
  glMatrixMode(GL_MODELVIEW);
  glLoadIdentity;

  glClearColor(0.208, 0.208, 0.208, 0.0);
  glClear(GL_COLOR_BUFFER_BIT or GL_DEPTH_BUFFER_BIT);

  glTranslatef(FCamX, FCamY, FCamZ);
  glRotatef(90, 0, 0, 1);
  glRotatef(90, 1, 0, 0);
  gluSphere(FQuad, 0.9, 20, 20);              // hip
  gluCylinder(FQuad, 0.8, 0.55, 5, 32, 32);   // thigh
  glTranslatef(0, 0, 5);                      // to the knee

  glPushMatrix;
  glRotatef(FModelDeg, 0, 1, 0);
  DrawShankAndFoot;                           // model leg
  glPopMatrix;

  if FShowMeas then
  begin
    glEnable(GL_BLEND);
    glEnable(GL_COLOR_MATERIAL);
    glDepthMask(GL_FALSE);
    glColor4f(1.0, 0.3, 0.3, 0.4);
    glPushMatrix;
    glRotatef(FMeasDeg, 0, 1, 0);
    DrawShankAndFoot;                         // measured leg (translucent)
    glPopMatrix;
    glDepthMask(GL_TRUE);
    glDisable(GL_COLOR_MATERIAL);
    glDisable(GL_BLEND);
  end;

  FGL.SwapBuffers;
end;

procedure TForm1.UpdateLegPose(Idx: Integer);
begin
  if (Length(FTrials) = 0) or (Idx < 0) or (Idx > High(FSim.ModelTheta)) then
    Exit;
  FModelDeg := FSim.ModelTheta[Idx] * 180 / Pi;
  FMeasDeg := FTrials[CurrentTrial].Theta[Idx] * 180 / Pi;
  FShowMeas := True;
  if FGL <> nil then FGL.Invalidate;
end;

procedure TForm1.StartPlayback;
begin
  FPlayIdx := 0;
  UpdateLegPose(0);
  tmrPlay.Enabled := True;
end;

procedure TForm1.tmrPlayTimer(Sender: TObject);
begin
  Inc(FPlayIdx);
  if FPlayIdx > High(FSim.ModelTheta) then
  begin
    tmrPlay.Enabled := False;
    Exit;
  end;
  UpdateLegPose(FPlayIdx);
end;

procedure TForm1.btnCamApplyClick(Sender: TObject);
var
  X, Y, Z: Double;
begin
  if not (TryStrToFloat(edCamX.Text, X, DotFormat) and
          TryStrToFloat(edCamY.Text, Y, DotFormat) and
          TryStrToFloat(edCamZ.Text, Z, DotFormat)) then
  begin
    ShowMessage('Invalid camera position');
    Exit;
  end;
  FCamX := X; FCamY := Y; FCamZ := Z;
  if FGL <> nil then FGL.Invalidate;
end;

end.
