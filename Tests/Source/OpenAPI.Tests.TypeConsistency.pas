{******************************************************************************}
{                                                                              }
{  Delphi OpenAPI 3 Generator                                                  }
{  Copyright (c) 2018 Paolo Rossi                                              }
{  https://github.com/paolo-rossi/delphi-openapi                               }
{                                                                              }
{  Licensed under the MIT license                                              }
{                                                                              }
{******************************************************************************}
unit OpenAPI.Tests.TypeConsistency;

interface

uses
  System.SysUtils, System.Generics.Collections, DUnitX.TestFramework,

  OpenAPI.IO,
  OpenAPI.Model.Classes;

type
  /// <summary>
  ///   Consistent types in the model: the parameter location as an enum, maps that keep the document order
  ///   (discriminator mapping, security requirements, OAuth scopes), whole numbers written without a fraction
  /// </summary>
  [TestFixture]
  [Category('types')]
  TTestOpenAPITypeConsistency = class(TObject)
  private
    /// <summary>
    ///   Loads AJSON and writes it back, compact
    /// </summary>
    function RoundTrip(const AJSON: string): string;

    /// <summary>
    ///   Checks that the keys appear in AText in the given order
    /// </summary>
    procedure CheckOrder(const AText: string; const AKeys: array of string);
  public
    [Test]
    procedure TestLocationFollowsIn;

    [Test]
    procedure TestSetLocationWritesIn;

    [Test]
    procedure TestUnknownLocationIsKept;

    [Test]
    procedure TestAddParameterWithEnum;

    [Test]
    procedure TestDiscriminatorMappingKeepsOrder;

    [Test]
    procedure TestSecurityRequirementKeepsOrder;

    [Test]
    procedure TestOAuthScopesKeepOrder;

    [Test]
    procedure TestOrderedMapsAreDictionaries;

    [Test]
    procedure TestWholeNumbersWithoutFraction;
  end;

implementation

uses
  OpenAPI.Model.Schema;

const
  Head = '{"openapi":"3.1.0","info":{"title":"t","version":"1"},"paths":{}';

{ TTestOpenAPITypeConsistency }

function TTestOpenAPITypeConsistency.RoundTrip(const AJSON: string): string;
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

procedure TTestOpenAPITypeConsistency.CheckOrder(const AText: string; const AKeys: array of string);
var
  LIndex: Integer;
  LPos: Integer;
  LLast: Integer;
begin
  LLast := 0;
  for LIndex := Low(AKeys) to High(AKeys) do
  begin
    LPos := AText.IndexOf('"' + AKeys[LIndex] + '"');
    Assert.IsTrue(LPos > LLast, Format('"%s" out of order in %s', [AKeys[LIndex], AText]));
    LLast := LPos;
  end;
end;

procedure TTestOpenAPITypeConsistency.TestLocationFollowsIn;
var
  LParameter: TOpenAPIParameter;
begin
  LParameter := TOpenAPIParameter.Create('id', 'path');
  try
    Assert.IsTrue(LParameter.Location.HasValue);
    Assert.IsTrue(LParameter.Location.Value = TParameterLocation.Path);

    LParameter.In_ := '';
    Assert.IsFalse(LParameter.Location.HasValue);
  finally
    LParameter.Free;
  end;
end;

procedure TTestOpenAPITypeConsistency.TestSetLocationWritesIn;
var
  LParameter: TOpenAPIParameter;
begin
  LParameter := TOpenAPIParameter.Create('id', TParameterLocation.Cookie);
  try
    Assert.AreEqual('cookie', LParameter.In_);

    LParameter.Location := TParameterLocation.Header;
    Assert.AreEqual('header', LParameter.In_);

    LParameter.Location := nil;
    Assert.AreEqual('', LParameter.In_);
  finally
    LParameter.Free;
  end;
end;

procedure TTestOpenAPITypeConsistency.TestUnknownLocationIsKept;
var
  LDocument: TOpenAPIDocument;
  LParameter: TOpenAPIParameter;
begin
  // "querystring" is a 3.2 location: unknown to the enum, kept as text
  LDocument := TOpenAPIIO.FromJSON(Head + ',"components":{"parameters":{"q":{"name":"q","in":"querystring"}}}}');
  try
    LParameter := LDocument.Components.Parameters['q'];
    Assert.AreEqual('querystring', LParameter.In_);
    Assert.IsFalse(LParameter.Location.HasValue);
    Assert.Contains(TOpenAPIIO.ToJSONString(LDocument, False), '"in":"querystring"');
  finally
    LDocument.Free;
  end;
end;

procedure TTestOpenAPITypeConsistency.TestAddParameterWithEnum;
var
  LDocument: TOpenAPIDocument;
  LOperation: TOpenAPIOperation;
  LParameter: TOpenAPIParameter;
begin
  LDocument := TOpenAPIDocument.Create(TOpenAPIVersion.v311);
  try
    LOperation := LDocument.AddPath('/pets/{id}').AddOperation(TOperationType.Get);
    LParameter := LOperation.AddParameter('id', TParameterLocation.Path);
    Assert.AreEqual('path', LParameter.In_);
    // The string and enum overloads find the same parameter
    Assert.AreSame(LParameter, LOperation.AddParameter('id', 'path'));

    Assert.AreEqual('query', LDocument.AddPath('/pets').AddParameter('limit', TParameterLocation.Query).In_);
    Assert.AreEqual('header',
      LDocument.Components.AddParameter('Trace', 'X-Trace', TParameterLocation.Header).In_);
  finally
    LDocument.Free;
  end;
end;

procedure TTestOpenAPITypeConsistency.TestDiscriminatorMappingKeepsOrder;
var
  LOut: string;
begin
  LOut := RoundTrip(Head + ',"components":{"schemas":{"Pet":{"type":"object","discriminator":{' +
    '"propertyName":"kind","mapping":{"zebra":"#/z","ant":"#/a","moose":"#/m"}}}}}}');
  CheckOrder(LOut, ['zebra', 'ant', 'moose']);
end;

procedure TTestOpenAPITypeConsistency.TestSecurityRequirementKeepsOrder;
var
  LOut: string;
begin
  LOut := RoundTrip(Head + ',"security":[{"zeta":[],"alpha":["read"],"mid":[],"kappa":[],"beta":[],"omega":[]}]}');
  CheckOrder(LOut, ['zeta', 'alpha', 'read', 'mid', 'kappa', 'beta', 'omega']);
end;

procedure TTestOpenAPITypeConsistency.TestOAuthScopesKeepOrder;
var
  LOut: string;
begin
  LOut := RoundTrip(Head + ',"components":{"securitySchemes":{"oauth":{"type":"oauth2","flows":{"implicit":{' +
    '"authorizationUrl":"https://example.com/auth","scopes":{"write":"w","admin":"a","read":"r"}}}}}}}');
  CheckOrder(LOut, ['write', 'admin', 'read']);
end;

procedure TTestOpenAPITypeConsistency.TestOrderedMapsAreDictionaries;
var
  LSchema: TOpenAPISchema;
  LMapping: TDictionary<string, string>;
begin
  // Code written against TDictionary keeps working with the ordered maps
  LSchema := TOpenAPISchema.Create;
  try
    LMapping := LSchema.Discriminator.Mapping;
    LMapping.Add('b', '#/b');
    LMapping.Add('a', '#/a');
    Assert.AreEqual(2, LSchema.Discriminator.Mapping.Count);
    Assert.AreEqual('b', LSchema.Discriminator.Mapping.Keys.ToArray[0]);
  finally
    LSchema.Free;
  end;
end;

procedure TTestOpenAPITypeConsistency.TestWholeNumbersWithoutFraction;
var
  LOut: string;
begin
  LOut := RoundTrip(Head + ',"components":{"schemas":{"S":{"type":"number","minimum":-5,"maximum":10,' +
    '"exclusiveMaximum":1.5,"multipleOf":0.01}}}}');
  Assert.Contains(LOut, '"minimum":-5,');
  Assert.Contains(LOut, '"maximum":10,');
  Assert.Contains(LOut, '"exclusiveMaximum":1.5');
  Assert.Contains(LOut, '"multipleOf":0.01');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestOpenAPITypeConsistency);

end.
