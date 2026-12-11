{******************************************************************************}
{                                                                              }
{  Delphi OpenAPI 3 Generator                                                  }
{  Copyright (c) 2018 Paolo Rossi                                              }
{  https://github.com/paolo-rossi/delphi-openapi                               }
{                                                                              }
{  Licensed under the MIT license                                              }
{                                                                              }
{******************************************************************************}
unit OpenAPI.Tests.SchemaKeywords;

interface

uses
  System.SysUtils, System.JSON, DUnitX.TestFramework,

  OpenAPI.Model.Schema,

  OpenAPI.Tests.Utils;

type
  /// <summary>
  ///   Schema keywords TOpenAPISchema doesn't model ($defs, $id, if/then/else, unevaluatedProperties...) are kept in
  ///   AdditionalKeywords when read, and written back, so a round-trip doesn't lose them. Modeled keywords and "x-"
  ///   extensions never end up there
  /// </summary>
  [TestFixture]
  [Category('schema')]
  TTestOpenAPISchemaKeywords = class(TObject)
  private
    /// <summary>
    ///   Reads AInput into a new TOpenAPISchema and writes it back. The caller frees the result
    /// </summary>
    function RoundTrip(const AInput: string): TJSONObject;

    /// <summary>
    ///   Asserts that every member of AInput is in AOutput with the same JSON
    /// </summary>
    procedure AssertKeepsAll(const AInput: string; AOutput: TJSONObject);
  public
    [Test]
    procedure TestRoundTripDefsWithLocalRef;

    [Test]
    procedure TestRoundTripUnmodeledKeywords;

    [Test]
    procedure TestRoundTripNestedUnmodeledKeyword;

    /// <summary>
    ///   "example" is deprecated in 3.1 but still valid: a 3.1 document keeps it as written. Only the 3.0 upgrade turns
    ///   it into "examples"
    /// </summary>
    [Test]
    procedure TestRoundTripDeprecatedExample;

    [Test]
    procedure TestModeledKeywordsAreNotAdditional;

    [Test]
    procedure TestExtensionsAreNotAdditional;

    [Test]
    procedure TestAdditionalKeywordSetInCodeIsWritten;

    [Test]
    procedure TestModeledValueWinsOverAdditionalKeyword;

    [Test]
    procedure TestAdditionalKeywordMakesSchemaNotEmpty;
  end;

implementation

procedure TTestOpenAPISchemaKeywords.AssertKeepsAll(const AInput: string; AOutput: TJSONObject);
var
  LInput: TJSONObject;
  LPair: TJSONPair;
  LValue: TJSONValue;
begin
  LInput := TJSONObject.ParseJSONValue(AInput) as TJSONObject;
  try
    for LPair in LInput do
    begin
      LValue := AOutput.GetValue(LPair.JsonString.Value);
      Assert.IsNotNull(LValue, Format('"%s" is missing from %s', [LPair.JsonString.Value, AOutput.ToJSON]));
      Assert.AreEqual(LPair.JsonValue.ToJSON, LValue.ToJSON, Format('"%s"', [LPair.JsonString.Value]));
    end;
  finally
    LInput.Free;
  end;
end;

function TTestOpenAPISchemaKeywords.RoundTrip(const AInput: string): TJSONObject;
var
  LSchema: TOpenAPISchema;
begin
  LSchema := TOpenAPISchema.Create;
  try
    TOpenAPITestUtils.DeserializeIntoSchema(AInput, LSchema);
    Result := TJSONObject.ParseJSONValue(TOpenAPITestUtils.SerializeSchema(LSchema)) as TJSONObject;
  finally
    LSchema.Free;
  end;
end;

procedure TTestOpenAPISchemaKeywords.TestRoundTripDefsWithLocalRef;
const
  Input = '{"$ref":"#/$defs/Node","$defs":{"Node":{"type":"object","properties":{"next":{"$ref":"#/$defs/Node"}}}}}';
var
  LOut: TJSONObject;
begin
  // Without $defs, the $ref (kept as written) would point to nothing
  LOut := RoundTrip(Input);
  try
    AssertKeepsAll(Input, LOut);
  finally
    LOut.Free;
  end;
end;

procedure TTestOpenAPISchemaKeywords.TestRoundTripUnmodeledKeywords;
const
  Input =
    '{"$id":"https://example.com/pet","$schema":"https://json-schema.org/draft/2020-12/schema","$anchor":"pet",' +
    '"$comment":"a note","type":"object","if":{"required":["kind"]},"then":{"required":["name"]},' +
    '"else":{"required":["id"]},"dependentSchemas":{"card":{"required":["billing"]}},' +
    '"dependentRequired":{"card":["cvv"]},"unevaluatedProperties":false,"deprecated":true,' +
    '"contentMediaType":"application/json","contentEncoding":"base64"}';
var
  LOut: TJSONObject;
begin
  LOut := RoundTrip(Input);
  try
    AssertKeepsAll(Input, LOut);
  finally
    LOut.Free;
  end;
end;

procedure TTestOpenAPISchemaKeywords.TestRoundTripNestedUnmodeledKeyword;
const
  Input = '{"type":"object","properties":{"old":{"type":"string","deprecated":true}},' +
    '"items":{"unevaluatedItems":false}}';
var
  LOut: TJSONObject;
begin
  LOut := RoundTrip(Input);
  try
    AssertKeepsAll(Input, LOut);
  finally
    LOut.Free;
  end;
end;

procedure TTestOpenAPISchemaKeywords.TestRoundTripDeprecatedExample;
const
  Input = '{"type":"object","example":{"id":1},"properties":{"name":{"type":"string","example":"Rex"}}}';
var
  LOut: TJSONObject;
begin
  LOut := RoundTrip(Input);
  try
    AssertKeepsAll(Input, LOut);
    Assert.IsNull(LOut.GetValue('examples'));
  finally
    LOut.Free;
  end;
end;

procedure TTestOpenAPISchemaKeywords.TestModeledKeywordsAreNotAdditional;
const
  // A broad sample of the modeled keywords, including the ones with a [NeonProperty] name or read by hand
  Input =
    '{"$ref":"#/components/schemas/Base","type":["string","null"],"title":"t","description":"d","format":"email",' +
    '"maximum":10,"exclusiveMaximum":11,"minimum":1,"exclusiveMinimum":0,"maxLength":5,"minLength":1,' +
    '"pattern":"^a","multipleOf":2,"readOnly":true,"writeOnly":false,"default":"a","const":"a","enum":["a"],' +
    '"examples":["a"],"allOf":[{}],"oneOf":[{}],"anyOf":[{}],"not":{},"required":["a"],"items":{},' +
    '"maxItems":3,"minItems":1,"uniqueItems":true,"prefixItems":[{}],"contains":{},"minContains":1,' +
    '"maxContains":2,"properties":{"a":{}},"patternProperties":{"^x":{}},"propertyNames":{},"maxProperties":4,' +
    '"minProperties":1,"additionalProperties":false,"discriminator":{"propertyName":"kind"},' +
    '"externalDocs":{"url":"https://example.com"},"xml":{"name":"a"}}';
var
  LSchema: TOpenAPISchema;
begin
  LSchema := TOpenAPISchema.Create;
  try
    TOpenAPITestUtils.DeserializeIntoSchema(Input, LSchema);
    Assert.AreEqual(0, LSchema.AdditionalKeywords.Count, LSchema.AdditionalKeywords.ToJSON);
  finally
    LSchema.Free;
  end;
end;

procedure TTestOpenAPISchemaKeywords.TestExtensionsAreNotAdditional;
var
  LSchema: TOpenAPISchema;
  LOut: TJSONObject;
begin
  LSchema := TOpenAPISchema.Create;
  try
    TOpenAPITestUtils.DeserializeIntoSchema('{"type":"string","x-internal":true}', LSchema);
    Assert.AreEqual(0, LSchema.AdditionalKeywords.Count, LSchema.AdditionalKeywords.ToJSON);
    Assert.IsNotNull(LSchema.Extensions.Values.GetValue('x-internal'));

    // Written once, from Extensions
    LOut := TJSONObject.ParseJSONValue(TOpenAPITestUtils.SerializeSchema(LSchema)) as TJSONObject;
    try
      Assert.AreEqual(1, Length(LOut.ToJSON.Split(['"x-internal"'])) - 1, LOut.ToJSON);
    finally
      LOut.Free;
    end;
  finally
    LSchema.Free;
  end;
end;

procedure TTestOpenAPISchemaKeywords.TestAdditionalKeywordSetInCodeIsWritten;
var
  LSchema: TOpenAPISchema;
  LOut: TJSONObject;
begin
  LSchema := TOpenAPISchema.Create;
  try
    LSchema.Type_ := 'string';
    LSchema.AdditionalKeywords.AddPair('deprecated', TJSONTrue.Create);

    LOut := TJSONObject.ParseJSONValue(TOpenAPITestUtils.SerializeSchema(LSchema)) as TJSONObject;
    try
      Assert.IsTrue(LOut.GetValue('deprecated') is TJSONTrue, LOut.ToJSON);
      Assert.AreEqual('string', LOut.GetValue('type').Value);
    finally
      LOut.Free;
    end;
  finally
    LSchema.Free;
  end;
end;

procedure TTestOpenAPISchemaKeywords.TestModeledValueWinsOverAdditionalKeyword;
var
  LSchema: TOpenAPISchema;
  LOut: TJSONObject;
begin
  LSchema := TOpenAPISchema.Create;
  try
    LSchema.MaxLength := 3;
    LSchema.AdditionalKeywords.AddPair('maxLength', TJSONNumber.Create(5));

    LOut := TJSONObject.ParseJSONValue(TOpenAPITestUtils.SerializeSchema(LSchema)) as TJSONObject;
    try
      Assert.AreEqual('3', LOut.GetValue('maxLength').ToJSON);
      Assert.AreEqual(1, Length(LOut.ToJSON.Split(['"maxLength"'])) - 1, LOut.ToJSON);
    finally
      LOut.Free;
    end;
  finally
    LSchema.Free;
  end;
end;

procedure TTestOpenAPISchemaKeywords.TestAdditionalKeywordMakesSchemaNotEmpty;
var
  LSchema: TOpenAPISchema;
begin
  LSchema := TOpenAPISchema.Create;
  try
    LSchema.AdditionalKeywords.AddPair('$comment', 'only this');
    Assert.IsFalse(LSchema.IsEmpty);
  finally
    LSchema.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestOpenAPISchemaKeywords);

end.
