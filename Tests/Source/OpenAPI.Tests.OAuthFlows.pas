{******************************************************************************}
{                                                                              }
{  Delphi OpenAPI 3 Generator                                                  }
{  Copyright (c) 2018 Paolo Rossi                                              }
{  https://github.com/paolo-rossi/delphi-openapi                               }
{                                                                              }
{  Licensed under the MIT license                                              }
{                                                                              }
{******************************************************************************}
unit OpenAPI.Tests.OAuthFlows;

interface

uses
  System.SysUtils, DUnitX.TestFramework,

  OpenAPI.IO,
  OpenAPI.Model.Classes;

type
  /// <summary>
  ///   OAuth Flows Object: only the flows that are set are written, each with the URLs it has and its scopes (REQUIRED,
  ///   so written even when empty)
  /// </summary>
  [TestFixture]
  [Category('security')]
  TTestOpenAPIOAuthFlows = class(TObject)
  private
    /// <summary>
    ///   Loads AJSON and writes it back, compact
    /// </summary>
    function RoundTrip(const AJSON: string): string;
  public
    [Test]
    procedure TestOnlyLoadedFlowIsWritten;

    [Test]
    procedure TestEmptyScopesAreKept;

    [Test]
    procedure TestBuiltFlowIsWritten;

    [Test]
    procedure TestFlowWithOnlyExtensionIsKept;

    [Test]
    procedure TestNoFlowsWritesEmptyObject;
  end;

implementation

const
  Head = '{"openapi":"3.1.0","info":{"title":"t","version":"1"},"paths":{},"components":{"securitySchemes":{' +
    '"oauth":{"type":"oauth2","flows":';

{ TTestOpenAPIOAuthFlows }

function TTestOpenAPIOAuthFlows.RoundTrip(const AJSON: string): string;
var
  LDocument: TOpenAPIDocument;
begin
  LDocument := TOpenAPIIO.FromJSON(AJSON);
  try
    Result := TOpenAPIIO.ToJSONString(LDocument, False);
  finally
    LDocument.Free;
  end;
end;

procedure TTestOpenAPIOAuthFlows.TestOnlyLoadedFlowIsWritten;
var
  LOut: string;
begin
  LOut := RoundTrip(Head + '{"implicit":{"authorizationUrl":"https://example.com/auth","scopes":{"read":"r"}}}}}}}');

  Assert.Contains(LOut, '"flows":{"implicit":{"authorizationUrl":"https://example.com/auth","scopes":{"read":"r"}}}');
  Assert.DoesNotContain(LOut, '"password"');
  Assert.DoesNotContain(LOut, '"clientCredentials"');
  Assert.DoesNotContain(LOut, '"authorizationCode"');
  // The implicit flow has no token URL
  Assert.DoesNotContain(LOut, '"tokenUrl"');
end;

procedure TTestOpenAPIOAuthFlows.TestEmptyScopesAreKept;
var
  LOut: string;
begin
  // "scopes" is REQUIRED: a flow without scopes has it as {}
  LOut := RoundTrip(Head + '{"clientCredentials":{"tokenUrl":"https://example.com/token","scopes":{}}}}}}}');

  Assert.Contains(LOut, '"flows":{"clientCredentials":{"tokenUrl":"https://example.com/token","scopes":{}}}');
end;

procedure TTestOpenAPIOAuthFlows.TestBuiltFlowIsWritten;
var
  LDocument: TOpenAPIDocument;
  LScheme: TOpenAPISecurityScheme;
  LOut: string;
begin
  LDocument := TOpenAPIDocument.Create(TOpenAPIVersion.v311);
  try
    LDocument.Info.Title := 't';
    LDocument.Info.Version := '1';
    LScheme := LDocument.Components.AddSecurityOAuth2('oauth', '');
    LScheme.Flows.AuthorizationCode.AuthorizationUrl := 'https://example.com/auth';
    LScheme.Flows.AuthorizationCode.TokenUrl := 'https://example.com/token';
    LScheme.Flows.AuthorizationCode.Scopes.Add('write', 'w');

    LOut := TOpenAPIIO.ToJSONString(LDocument, False);
    // An empty description isn't written
    Assert.DoesNotContain(LOut, '"description"');
    Assert.Contains(LOut, '"flows":{"authorizationCode":{"authorizationUrl":"https://example.com/auth",' +
      '"tokenUrl":"https://example.com/token","scopes":{"write":"w"}}}');
  finally
    LDocument.Free;
  end;
end;

procedure TTestOpenAPIOAuthFlows.TestFlowWithOnlyExtensionIsKept;
var
  LOut: string;
begin
  LOut := RoundTrip(Head + '{"password":{"x-note":"todo"}}}}}}');

  Assert.Contains(LOut, '"password":{');
  Assert.Contains(LOut, '"x-note":"todo"');
end;

procedure TTestOpenAPIOAuthFlows.TestNoFlowsWritesEmptyObject;
var
  LOut: string;
begin
  LOut := RoundTrip(Head + '{}}}}}');

  Assert.Contains(LOut, '"flows":{}');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestOpenAPIOAuthFlows);

end.
