{******************************************************************************}
{                                                                              }
{  Delphi OpenAPI 3 Generator                                                  }
{  Copyright (c) 2018 Paolo Rossi                                              }
{  https://github.com/paolo-rossi/delphi-openapi                               }
{                                                                              }
{  Licensed under the MIT license                                              }
{                                                                              }
{******************************************************************************}
unit OpenAPI.Tests.Maps;

interface

uses
  System.SysUtils, System.Classes, System.JSON, System.Generics.Collections, DUnitX.TestFramework,

  Neon.Core.Types,
  Neon.Core.Persistence,
  Neon.Core.Persistence.JSON,

  OpenAPI.Model.Base,
  OpenAPI.Model.Classes,
  OpenAPI.Model.Schema,

  OpenAPI.Tests.Utils;

type
  /// <summary>
  ///   The owning maps (TOpenAPIModelMap): value ownership, and insertion order when written
  /// </summary>
  [TestFixture]
  [Category('maps')]
  TTestOpenAPIMaps = class(TObject)
  private
    FDocument: TOpenAPIDocument;
    FErrors: TStringList;
    function Config: INeonConfiguration;
    class function KeysOf(AValue: TJSONValue): string; static;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;

    [Test]
    procedure TestRemoveFreesValue;

    [Test]
    procedure TestReplaceFreesOldValue;

    [Test]
    procedure TestClearFreesValues;

    [Test]
    procedure TestExtractDoesNotFreeValue;

    [Test]
    procedure TestReadOrderIsKept;

    [Test]
    procedure TestAddOrderIsKept;

    [Test]
    procedure TestOrderAfterRemove;
  end;

  /// <summary>
  ///   TOpenAPIOrderedDictionary, the base of every map: each way of reading it follows the insertion order
  /// </summary>
  [TestFixture]
  [Category('maps')]
  TTestOpenAPIOrderedDictionary = class(TObject)
  private
    FMap: TOpenAPIOrderedDictionary<string, Integer>;

    /// <summary>
    ///   "key=value,..." from the pair enumerator, then "|" and the same from Keys and Values, then from ToArray
    /// </summary>
    function Dump: string;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;

    [Test]
    procedure TestInsertionOrder;

    [Test]
    procedure TestSetValueKeepsPlace;

    [Test]
    procedure TestRemoveAndAddAgain;

    [Test]
    procedure TestExtract;

    [Test]
    procedure TestClear;

    [Test]
    procedure TestEnumerableView;
  end;

implementation

{ TTestOpenAPIMaps }

procedure TTestOpenAPIMaps.Setup;
begin
  FDocument := TOpenAPITestUtils.NewDocument;
  FErrors := TStringList.Create;
end;

procedure TTestOpenAPIMaps.TearDown;
begin
  FErrors.Free;
  FDocument.Free;
end;

function TTestOpenAPIMaps.Config: INeonConfiguration;
var
  LErrors: TStringList;
begin
  LErrors := FErrors;
  Result := TOpenAPITestUtils.Config;
  Result.SetPrettyPrint(False);
  Result.SetOnError(
    procedure (const AMessage: string; AOperation: TNeonOperation)
    begin
      LErrors.Add(AMessage);
    end
  );
end;

class function TTestOpenAPIMaps.KeysOf(AValue: TJSONValue): string;
var
  LPair: TJSONPair;
begin
  Result := '';
  if not (AValue is TJSONObject) then
    Exit('<not an object>');
  for LPair in TJSONObject(AValue) do
  begin
    if Result <> '' then
      Result := Result + ',';
    Result := Result + LPair.JsonString.Value;
  end;
end;

procedure TTestOpenAPIMaps.TestRemoveFreesValue;
begin
  // A value that isn't freed is reported as a leak by the test run
  FDocument.Components.AddSchema('A').Type_ := 'string';
  FDocument.Components.Schemas.Remove('A');
  Assert.AreEqual(0, FDocument.Components.Schemas.Count);
end;

procedure TTestOpenAPIMaps.TestReplaceFreesOldValue;
var
  LSchema: TOpenAPISchema;
begin
  FDocument.Components.AddSchema('A').Type_ := 'string';
  LSchema := TOpenAPISchema.Create;
  LSchema.Type_ := 'integer';
  FDocument.Components.Schemas.AddOrSetValue('A', LSchema);

  Assert.AreEqual(1, FDocument.Components.Schemas.Count);
  Assert.AreEqual('integer', FDocument.Components.Schemas['A'].Type_.Value);
end;

procedure TTestOpenAPIMaps.TestClearFreesValues;
begin
  FDocument.Components.AddSchema('A');
  FDocument.Components.AddSchema('B');
  FDocument.Components.Schemas.Clear;
  Assert.AreEqual(0, FDocument.Components.Schemas.Count);

  // Still usable after Clear
  FDocument.Components.AddSchema('C');
  Assert.AreEqual(1, FDocument.Components.Schemas.Count);
end;

procedure TTestOpenAPIMaps.TestExtractDoesNotFreeValue;
var
  LSchema: TOpenAPISchema;
begin
  FDocument.Components.AddSchema('A').Type_ := 'string';
  LSchema := FDocument.Components.Schemas.ExtractPair('A').Value;
  try
    Assert.AreEqual(0, FDocument.Components.Schemas.Count);
    Assert.AreEqual('string', LSchema.Type_.Value);
  finally
    LSchema.Free;
  end;
end;

procedure TTestOpenAPIMaps.TestReadOrderIsKept;
const
  DocJSON =
    '{"openapi":"3.1.1","info":{"title":"t","version":"1"},"paths":{' +
    '"/zeta":{"get":{"responses":{"404":{"description":"no"},"200":{"description":"ok"},"default":{"description":"e"}}}},' +
    '"/alpha":{"get":{"responses":{"200":{"description":"ok"}}}},' +
    '"/mid":{"get":{"responses":{"200":{"description":"ok"}}}}},' +
    '"components":{"schemas":{"Zebra":{"type":"object","properties":{"z":{"type":"string"},"a":{"type":"string"},"m":{"type":"string"}}},' +
    '"Apple":{"type":"string"},"Mango":{"type":"string"}}}}';
var
  LIn: TJSONValue;
  LOut: TJSONObject;
begin
  LIn := TJSONObject.ParseJSONValue(DocJSON);
  try
    TNeon.JSONToObject(FDocument, LIn, Config);
  finally
    LIn.Free;
  end;

  LOut := TNeon.ObjectToJSON(FDocument, Config) as TJSONObject;
  try
    Assert.AreEqual('', FErrors.Text, 'Neon logged errors');
    Assert.AreEqual('/zeta,/alpha,/mid', KeysOf(LOut.Values['paths']));
    Assert.AreEqual('404,200,default', KeysOf(LOut.FindValue('paths./zeta.get.responses')));
    Assert.AreEqual('Zebra,Apple,Mango', KeysOf(LOut.FindValue('components.schemas')));
    Assert.AreEqual('z,a,m', KeysOf(LOut.FindValue('components.schemas.Zebra.properties')));
  finally
    LOut.Free;
  end;
end;

procedure TTestOpenAPIMaps.TestAddOrderIsKept;
var
  LOut: TJSONObject;
begin
  FDocument.Info.Title := 't';
  FDocument.Info.Version := '1';
  FDocument.AddPath('/users').AddOperation(TOperationType.Get).AddResponse(200).Description := 'ok';
  FDocument.AddPath('/accounts').AddOperation(TOperationType.Get).AddResponse(200).Description := 'ok';
  FDocument.AddPath('/orders').AddOperation(TOperationType.Get).AddResponse(200).Description := 'ok';
  FDocument.Components.AddSchema('User').Type_ := 'object';
  FDocument.Components.AddSchema('Account').Type_ := 'object';

  LOut := TNeon.ObjectToJSON(FDocument, Config) as TJSONObject;
  try
    Assert.AreEqual('/users,/accounts,/orders', KeysOf(LOut.Values['paths']));
    Assert.AreEqual('User,Account', KeysOf(LOut.FindValue('components.schemas')));
  finally
    LOut.Free;
  end;
end;

procedure TTestOpenAPIMaps.TestOrderAfterRemove;
var
  LOut: TJSONObject;
begin
  FDocument.Components.AddSchema('C').Type_ := 'string';
  FDocument.Components.AddSchema('A').Type_ := 'string';
  FDocument.Components.AddSchema('B').Type_ := 'string';
  FDocument.Components.Schemas.Remove('A');
  FDocument.Components.AddSchema('A').Type_ := 'string';

  LOut := TNeon.ObjectToJSON(FDocument, Config) as TJSONObject;
  try
    Assert.AreEqual('C,B,A', KeysOf(LOut.FindValue('components.schemas')));
  finally
    LOut.Free;
  end;
end;

{ TTestOpenAPIOrderedDictionary }

procedure TTestOpenAPIOrderedDictionary.Setup;
const
  // More keys than the hash order would keep by chance
  Keys: array[0..7] of string = ('zeta', 'alpha', 'mu', 'beta', 'omega', 'delta', 'kappa', 'gamma');
var
  LIndex: Integer;
begin
  FMap := TOpenAPIOrderedDictionary<string, Integer>.Create;
  for LIndex := Low(Keys) to High(Keys) do
    FMap.Add(Keys[LIndex], LIndex);
end;

procedure TTestOpenAPIOrderedDictionary.TearDown;
begin
  FMap.Free;
end;

function TTestOpenAPIOrderedDictionary.Dump: string;
var
  LPair: TPair<string, Integer>;
  LKey: string;
  LValue: Integer;
  LPairs, LKeys, LValues, LArray: TStringList;
begin
  LPairs := TStringList.Create;
  LKeys := TStringList.Create;
  LValues := TStringList.Create;
  LArray := TStringList.Create;
  try
    for LPair in FMap do
      LPairs.Add(LPair.Key + '=' + LPair.Value.ToString);
    for LKey in FMap.Keys do
      LKeys.Add(LKey);
    for LValue in FMap.Values do
      LValues.Add(LValue.ToString);
    for LPair in FMap.ToArray do
      LArray.Add(LPair.Key + '=' + LPair.Value.ToString);

    // Every view must agree with the pairs
    Assert.AreEqual(LPairs.CommaText, LArray.CommaText, 'ToArray');
    Assert.AreEqual(string.Join(',', FMap.Keys.ToArray), LKeys.CommaText, 'Keys.ToArray');
    Assert.AreEqual(FMap.Count, LKeys.Count, 'Keys');
    Assert.AreEqual(FMap.Count, LValues.Count, 'Values');
    Result := LPairs.CommaText;
  finally
    LArray.Free;
    LValues.Free;
    LKeys.Free;
    LPairs.Free;
  end;
end;

procedure TTestOpenAPIOrderedDictionary.TestInsertionOrder;
begin
  Assert.AreEqual('zeta=0,alpha=1,mu=2,beta=3,omega=4,delta=5,kappa=6,gamma=7', Dump);
end;

procedure TTestOpenAPIOrderedDictionary.TestSetValueKeepsPlace;
begin
  FMap['mu'] := 20;
  FMap.AddOrSetValue('zeta', 10);
  Assert.AreEqual('zeta=10,alpha=1,mu=20,beta=3,omega=4,delta=5,kappa=6,gamma=7', Dump);
end;

procedure TTestOpenAPIOrderedDictionary.TestRemoveAndAddAgain;
begin
  FMap.Remove('alpha');
  FMap.Remove('gamma');
  FMap.Remove('missing');
  FMap.Add('alpha', 9);
  Assert.AreEqual('zeta=0,mu=2,beta=3,omega=4,delta=5,kappa=6,alpha=9', Dump);
end;

procedure TTestOpenAPIOrderedDictionary.TestExtract;
begin
  Assert.AreEqual(4, FMap.ExtractPair('omega').Value);
  Assert.AreEqual('zeta=0,alpha=1,mu=2,beta=3,delta=5,kappa=6,gamma=7', Dump);
end;

procedure TTestOpenAPIOrderedDictionary.TestClear;
begin
  FMap.Clear;
  Assert.AreEqual('', Dump);
  FMap.Add('b', 1);
  FMap.Add('a', 2);
  Assert.AreEqual('b=1,a=2', Dump);

  // The last key removed
  FMap.Remove('b');
  FMap.Remove('a');
  Assert.AreEqual('', Dump);
end;

procedure TTestOpenAPIOrderedDictionary.TestEnumerableView;
var
  LEnumerable: TEnumerable<TPair<string, Integer>>;
  LPair: TPair<string, Integer>;
  LKeys: string;
begin
  // Through the TEnumerable view too (DoGetEnumerator)
  LEnumerable := FMap;
  LKeys := '';
  for LPair in LEnumerable do
    LKeys := LKeys + LPair.Key + ',';
  Assert.AreEqual('zeta,alpha,mu,beta,omega,delta,kappa,gamma,', LKeys);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestOpenAPIMaps);
  TDUnitX.RegisterTestFixture(TTestOpenAPIOrderedDictionary);

end.
