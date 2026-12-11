{******************************************************************************}
{                                                                              }
{  Delphi OpenAPI 3 Generator                                                  }
{  Copyright (c) 2018 Paolo Rossi                                              }
{  https://github.com/paolo-rossi/delphi-openapi                               }
{                                                                              }
{  Licensed under the MIT license                                              }
{                                                                              }
{******************************************************************************}
program DemoOpenAPI;

uses
  Vcl.Forms,
  Demo.Form.Main in 'Demo.Form.Main.pas' {frmMain},
  OpenAPI.Core.Interfaces in '..\..\Source\OpenAPI.Core.Interfaces.pas',
  OpenAPI.Core.Exceptions in '..\..\Source\OpenAPI.Core.Exceptions.pas',
  OpenAPI.Core.Upgrade in '..\..\Source\OpenAPI.Core.Upgrade.pas',
  OpenAPI.Core.Walker in '..\..\Source\OpenAPI.Core.Walker.pas',
  OpenAPI.Core.Resolver in '..\..\Source\OpenAPI.Core.Resolver.pas',
  OpenAPI.Core.Validator in '..\..\Source\OpenAPI.Core.Validator.pas',
  OpenAPI.IO in '..\..\Source\OpenAPI.IO.pas',
  OpenAPI.Neon.Schema in '..\..\Source\OpenAPI.Neon.Schema.pas',
  OpenAPI.Model.Any in '..\..\Source\OpenAPI.Model.Any.pas',
  OpenAPI.Model.Schema in '..\..\Source\OpenAPI.Model.Schema.pas',
  OpenAPI.Model.Classes in '..\..\Source\OpenAPI.Model.Classes.pas',
  OpenAPI.Model.Reference in '..\..\Source\OpenAPI.Model.Reference.pas',
  OpenAPI.Model.Expressions in '..\..\Source\OpenAPI.Model.Expressions.pas',
  OpenAPI.Model.JsonPointer in '..\..\Source\OpenAPI.Model.JsonPointer.pas',
  OpenAPI.Neon.Serializers in '..\..\Source\OpenAPI.Neon.Serializers.pas',
  OpenAPI.Model.Base in '..\..\Source\OpenAPI.Model.Base.pas';

{$R *.res}

begin
  ReportMemoryLeaksOnShutdown := True;
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.CreateForm(TfrmMain, frmMain);
  Application.Run;
end.
