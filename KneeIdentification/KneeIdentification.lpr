program KneeIdentification;

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}
  cthreads,
  {$ENDIF}
  Interfaces, // this includes the LCL widgetset
  Forms, SysUtils, tachartlazaruspkg, Unit1, KneeData;

{$R *.res}

begin
  { Headless self-test mode: run the numerical checks and exit with the
    number of failures as the exit code. }
  if ParamStr(1) = '--selftest' then
  begin
    DefaultFormatSettings.DecimalSeparator := '.';
    Halt(RunSelfTest(ParamStr(2)));
  end;
  { Headless export of the report experiments: --export DATAFILE OUTDIR }
  if ParamStr(1) = '--export' then
  begin
    DefaultFormatSettings.DecimalSeparator := '.';
    Halt(RunExport(ParamStr(2), ParamStr(3)));
  end;

  RequireDerivedFormResource := True;
  Application.Scaled := True;
  Application.Initialize;
  Application.CreateForm(TForm1, Form1);
  Application.Run;
end.
