{******************************************************************************}
{                                                                              }
{  Delphi OpenAPI 3 Generator                                                  }
{  Copyright (c) 2018 Paolo Rossi                                              }
{  https://github.com/paolo-rossi/delphi-openapi                               }
{                                                                              }
{  Licensed under the MIT license                                              }
{                                                                              }
{******************************************************************************}
unit OpenAPI.Tests.BooleanSchema;

interface

uses
  System.SysUtils, System.JSON, DUnitX.TestFramework,

  OpenAPI.Model.Schema,

  OpenAPI.Tests.Utils;

type
  /// <summary>
  ///   JSON Schema 2020-12 boolean schemas: true (accepts anything) and false (accepts nothing) are valid wherever a
  ///   schema is allowed (additionalProperties, items, not, property values...). A boolean must survive a read/write
  ///   round-trip unchanged: dropping it changes the meaning of the schema (a closed object becomes open, "not: true"
  ///   becomes "{}")
  /// </summary>
  [TestFixture]
  [Category('schema')]
  TTestOpenAPIBooleanSchema = class(TObject)
  private
    /// <summary>
    ///   Reads AInput into a new TOpenAPISchema and writes it back. The caller frees the result
    /// </summary>
    function RoundTrip(const AInput: string): TJSONObject;
    procedure AssertMember(AJSON: TJSONObject; const AName: string; AExpected: Boolean);
  public
    [Test]
    procedure TestWriteAdditionalPropertiesAllowedUsesSpecKey;

    [Test]
    procedure TestRoundTripAdditionalPropertiesFalse;

    [Test]
    procedure TestRoundTripAdditionalPropertiesTrue;

    [Test]
    procedure TestRoundTripAdditionalPropertiesSchema;

    [Test]
    procedure TestRoundTripItemsFalse;

    [Test]
    procedure TestRoundTripNotTrue;

    [Test]
    procedure TestRoundTripPropertyFalse;

    [Test]
    procedure TestReadAdditionalPropertiesFalseSetsAllowed;

    [Test]
    procedure TestAllowedNullKeepsFullSchema;
  end;

implementation

procedure TTestOpenAPIBooleanSchema.AssertMember(AJSON: TJSONObject; const AName: string; AExpected: Boolean);
var
  LValue: TJSONValue;
begin
  LValue := AJSON.Values[AName];
  Assert.IsNotNull(LValue, Format('"%s" is missing from %s', [AName, AJSON.ToJSON]));
  Assert.IsTrue(LValue is TJSONBool, Format('"%s" is not a boolean in %s', [AName, AJSON.ToJSON]));
  Assert.AreEqual(AExpected, TJSONBool(LValue).AsBoolean, Format('"%s" in %s', [AName, AJSON.ToJSON]));
end;

function TTestOpenAPIBooleanSchema.RoundTrip(const AInput: string): TJSONObject;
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

procedure TTestOpenAPIBooleanSchema.TestWriteAdditionalPropertiesAllowedUsesSpecKey;
var
  LSchema: TOpenAPISchema;
  LOut: TJSONObject;
begin
  LSchema := TOpenAPISchema.Create;
  try
    LSchema.Type_ := 'object';
    LSchema.AdditionalPropertiesAllowed := False;
    LOut := TJSONObject.ParseJSONValue(TOpenAPITestUtils.SerializeSchema(LSchema)) as TJSONObject;
    try
      AssertMember(LOut, 'additionalProperties', False);
      Assert.IsNull(LOut.Values['additionalPropertiesAllowed'], 'Not a JSON Schema keyword: ' + LOut.ToJSON);
    finally
      LOut.Free;
    end;
  finally
    LSchema.Free;
  end;
end;

procedure TTestOpenAPIBooleanSchema.TestRoundTripAdditionalPropertiesFalse;
var
  LOut: TJSONObject;
begin
  LOut := RoundTrip('{"type":"object","additionalProperties":false}');
  try
    AssertMember(LOut, 'additionalProperties', False);
    Assert.IsNull(LOut.Values['additionalPropertiesAllowed'], 'Not a JSON Schema keyword: ' + LOut.ToJSON);
  finally
    LOut.Free;
  end;
end;

procedure TTestOpenAPIBooleanSchema.TestRoundTripAdditionalPropertiesTrue;
var
  LOut: TJSONObject;
begin
  LOut := RoundTrip('{"type":"object","additionalProperties":true}');
  try
    AssertMember(LOut, 'additionalProperties', True);
  finally
    LOut.Free;
  end;
end;

procedure TTestOpenAPIBooleanSchema.TestRoundTripAdditionalPropertiesSchema;
var
  LOut: TJSONObject;
  LValue: TJSONValue;
begin
  // Already works: guards the object form while the boolean form is fixed
  LOut := RoundTrip('{"type":"object","additionalProperties":{"type":"string"}}');
  try
    LValue := LOut.Values['additionalProperties'];
    Assert.IsTrue(LValue is TJSONObject, LOut.ToJSON);
    Assert.AreEqual('string', TJSONObject(LValue).Values['type'].Value);
  finally
    LOut.Free;
  end;
end;

procedure TTestOpenAPIBooleanSchema.TestRoundTripItemsFalse;
var
  LOut: TJSONObject;
begin
  LOut := RoundTrip('{"type":"array","prefixItems":[{"type":"string"}],"items":false}');
  try
    AssertMember(LOut, 'items', False);
  finally
    LOut.Free;
  end;
end;

procedure TTestOpenAPIBooleanSchema.TestRoundTripNotTrue;
var
  LOut: TJSONObject;
begin
  // "not: true" accepts nothing: written back as {} it would accept everything
  LOut := RoundTrip('{"not":true}');
  try
    AssertMember(LOut, 'not', True);
  finally
    LOut.Free;
  end;
end;

procedure TTestOpenAPIBooleanSchema.TestRoundTripPropertyFalse;
var
  LOut: TJSONObject;
  LProps: TJSONValue;
begin
  // A boolean as a map value (here: a property that must not be present)
  LOut := RoundTrip('{"type":"object","properties":{"name":{"type":"string"},"legacy":false}}');
  try
    LProps := LOut.Values['properties'];
    Assert.IsTrue(LProps is TJSONObject, LOut.ToJSON);
    AssertMember(TJSONObject(LProps), 'legacy', False);
  finally
    LOut.Free;
  end;
end;

procedure TTestOpenAPIBooleanSchema.TestReadAdditionalPropertiesFalseSetsAllowed;
var
  LSchema: TOpenAPISchema;
begin
  LSchema := TOpenAPISchema.Create;
  try
    TOpenAPITestUtils.DeserializeIntoSchema('{"type":"object","additionalProperties":false}', LSchema);

    Assert.IsTrue(LSchema.AdditionalPropertiesAllowed.HasValue);
    Assert.IsFalse(LSchema.AdditionalPropertiesAllowed.Value);
    Assert.IsTrue(LSchema.AdditionalProperties.BooleanSchema.HasValue);
  finally
    LSchema.Free;
  end;
end;

procedure TTestOpenAPIBooleanSchema.TestAllowedNullKeepsFullSchema;
var
  LSchema: TOpenAPISchema;
begin
  LSchema := TOpenAPISchema.Create;
  try
    // A full schema in AdditionalProperties: the shortcut reads null, and setting it to null leaves the schema alone
    TOpenAPITestUtils.DeserializeIntoSchema('{"type":"object","additionalProperties":{"type":"string"}}', LSchema);
    Assert.IsTrue(LSchema.AdditionalPropertiesAllowed.IsNull);

    LSchema.AdditionalPropertiesAllowed := nil;
    Assert.IsNotNull(LSchema.AdditionalProperties);
    Assert.AreEqual('string', LSchema.AdditionalProperties.Type_.Value);

    // A boolean one is removed by null
    LSchema.AdditionalPropertiesAllowed := True;
    Assert.IsTrue(LSchema.AdditionalPropertiesAllowed.Value);
    LSchema.AdditionalPropertiesAllowed := nil;
    Assert.IsNull(LSchema.AdditionalProperties);
  finally
    LSchema.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestOpenAPIBooleanSchema);

end.
