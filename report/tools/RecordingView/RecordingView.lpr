program RecordingView;

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}
  cthreads,
  {$ENDIF}
  Interfaces, // this includes the LCL widgetset
  Forms, SysUtils, tachartlazaruspkg, Unit1;

{$R *.res}

begin
  DefaultFormatSettings.DecimalSeparator := '.';
  { Headless check: --check [DATAFILE] }
  if ParamStr(1) = '--check' then
    Halt(RunCheck(ParamStr(2)));

  RequireDerivedFormResource := True;
  Application.Scaled := True;
  Application.Initialize;
  Application.CreateForm(TForm1, Form1);
  Application.Run;
end.
