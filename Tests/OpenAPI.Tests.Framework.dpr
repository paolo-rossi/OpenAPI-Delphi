{******************************************************************************}
{                                                                              }
{  Delphi OpenAPI 3 Generator                                                  }
{  Copyright (c) 2018 Paolo Rossi                                              }
{  https://github.com/paolo-rossi/delphi-openapi                               }
{                                                                              }
{  Licensed under the MIT license                                              }
{                                                                              }
{******************************************************************************}
program OpenAPI.Tests.Framework;

{$IFNDEF DEBUG}
{$IFNDEF TESTINSIGHT}
{$APPTYPE CONSOLE}
{$ENDIF}
{$ENDIF}
{$STRONGLINKTYPES ON}
uses
  System.SysUtils,
  {$IFDEF TESTINSIGHT}
  TestInsight.DUnitX,
  {$ENDIF }
  {$IFDEF DEBUG}
  DUnitX.Loggers.GUI.VCL,
  {$ENDIF }
  DUnitX.Loggers.Console,
  DUnitX.Loggers.Xml.NUnit,
  DUnitX.TestFramework,

  OpenAPI.Tests.Utils in 'Source\OpenAPI.Tests.Utils.pas',
  OpenAPI.Tests.Schema in 'Source\OpenAPI.Tests.Schema.pas',
  OpenAPI.Tests.Document in 'Source\OpenAPI.Tests.Document.pas',
  OpenAPI.Tests.Reference in 'Source\OpenAPI.Tests.Reference.pas',
  OpenAPI.Tests.ReferenceIO in 'Source\OpenAPI.Tests.ReferenceIO.pas',
  OpenAPI.Tests.Any in 'Source\OpenAPI.Tests.Any.pas',
  OpenAPI.Tests.Security in 'Source\OpenAPI.Tests.Security.pas',
  OpenAPI.Tests.Maps in 'Source\OpenAPI.Tests.Maps.pas',
  OpenAPI.Tests.Xml in 'Source\OpenAPI.Tests.Xml.pas',
  OpenAPI.Tests.BooleanSchema in 'Source\OpenAPI.Tests.BooleanSchema.pas',
  OpenAPI.Tests.SchemaKeywords in 'Source\OpenAPI.Tests.SchemaKeywords.pas',
  OpenAPI.Tests.CallbacksLinks in 'Source\OpenAPI.Tests.CallbacksLinks.pas',
  OpenAPI.Tests.Upgrade in 'Source\OpenAPI.Tests.Upgrade.pas',
  OpenAPI.Tests.DocumentIO in 'Source\OpenAPI.Tests.DocumentIO.pas',
  OpenAPI.Tests.SchemaIsEmpty in 'Source\OpenAPI.Tests.SchemaIsEmpty.pas',
  OpenAPI.Tests.TypeConsistency in 'Source\OpenAPI.Tests.TypeConsistency.pas',
  OpenAPI.Tests.OAuthFlows in 'Source\OpenAPI.Tests.OAuthFlows.pas',
  OpenAPI.Tests.SchemaGenerator in 'Source\OpenAPI.Tests.SchemaGenerator.pas',
  OpenAPI.Tests.Validation in 'Source\OpenAPI.Tests.Validation.pas',
  OpenAPI.Tests.Expressions in 'Source\OpenAPI.Tests.Expressions.pas',
  OpenAPI.Tests.Ownership in 'Source\OpenAPI.Tests.Ownership.pas';

var
  runner : ITestRunner;
  results : IRunResults;
  logger : ITestLogger;
  nunitLogger : ITestLogger;
begin
  ReportMemoryLeaksOnShutdown := True;
{$IFDEF TESTINSIGHT}
  TestInsight.DUnitX.RunRegisteredTests;
  Exit;
{$ENDIF}
{$IFDEF DEBUG}
  DUnitX.Loggers.GUI.VCL.Run;
  Exit;
{$ENDIF}
  try
    //Check command line options, will exit if invalid
    TDUnitX.CheckCommandLine;
    //Create the test runner
    runner := TDUnitX.CreateRunner;
    //Tell the runner to use RTTI to find Fixtures
    runner.UseRTTI := True;
    //tell the runner how we will log things
    //Log to the console window
    logger := TDUnitXConsoleLogger.Create(true);
    runner.AddLogger(logger);
    //Generate an NUnit compatible XML File
    nunitLogger := TDUnitXXMLNUnitFileLogger.Create(TDUnitX.Options.XMLOutputFile);
    runner.AddLogger(nunitLogger);
    runner.FailsOnNoAsserts := False; //When true, Assertions must be made during tests;

    //Run tests
    results := runner.Execute;
    if not results.AllPassed then
      System.ExitCode := EXIT_ERRORS;

    {$IFNDEF CI}
    //We don't want this happening when running under CI.
    if TDUnitX.Options.ExitBehavior = TDUnitXExitBehavior.Pause then
    begin
      System.Write('Done.. press <Enter> key to quit.');
      System.Readln;
    end;
    {$ENDIF}
  except
    on E: Exception do
      System.Writeln(E.ClassName, ': ', E.Message);
  end;
end.
