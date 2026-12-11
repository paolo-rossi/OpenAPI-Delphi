{******************************************************************************}
{                                                                              }
{  Delphi OpenAPI 3 Generator                                                  }
{  Copyright (c) 2018 Paolo Rossi                                              }
{  https://github.com/paolo-rossi/delphi-openapi                               }
{                                                                              }
{  Licensed under the MIT license                                              }
{                                                                              }
{******************************************************************************}
unit OpenAPI.Tests.SchemaIsEmpty;

interface

uses
  System.SysUtils, System.Rtti, System.TypInfo, System.JSON, DUnitX.TestFramework,

  Neon.Core.Nullables,

  OpenAPI.Model.Any,
  OpenAPI.Model.Base,
  OpenAPI.Model.Reference,
  OpenAPI.Model.Schema,
  OpenAPI.IO,
  OpenAPI.Model.Classes;

type
  /// <summary>
  ///   Guards TOpenAPISchema.IsEmpty against drift: it lists every field by hand, and a field missing from it makes a
  ///   schema with only that field count as empty, so it's written as {} or omitted and the value is lost. For every
  ///   public property, found through RTTI, a fresh schema gets only that property set and must not be empty. A
  ///   property of a type the test doesn't know how to set fails the test too, so new kinds of fields can't slip by
  /// </summary>
  [TestFixture]
  [Category('schema')]
  TTestOpenAPISchemaIsEmpty = class(TObject)
  private
    /// <summary>
    ///   Sets AProp on ASchema to a non-empty value. False when the property's type isn't handled
    /// </summary>
    function SetSomething(ASchema: TOpenAPISchema; AProp: TRttiProperty): Boolean;
  public
    [Test]
    procedure TestEveryPropertyMakesSchemaNotEmpty;

    [Test]
    procedure TestFreshSchemaIsEmpty;

    [Test]
    procedure TestExtensionOnlySchemaIsKept;
  end;

implementation

const
  /// <summary>
  ///   Properties that aren't schema content, so they don't count for IsEmpty: Explicit is a marker (keep the schema
  ///   even when empty), AdditionalPropertiesAllowed a shortcut over AdditionalProperties (covered by that property)
  /// </summary>
  NotContent: array[0..1] of string = ('Explicit', 'AdditionalPropertiesAllowed');

function IsNotContent(const AName: string): Boolean;
var
  LName: string;
begin
  for LName in NotContent do
    if SameText(LName, AName) then
      Exit(True);
  Result := False;
end;

{ TTestOpenAPISchemaIsEmpty }

function TTestOpenAPISchemaIsEmpty.SetSomething(ASchema: TOpenAPISchema; AProp: TRttiProperty): Boolean;
var
  LHandle: PTypeInfo;
  LObj: TObject;
  LAny: TOpenAPIAny;
begin
  Result := True;
  LHandle := AProp.PropertyType.Handle;

  // Value types
  if LHandle = TypeInfo(NullString) then
    AProp.SetValue(ASchema, TValue.From<NullString>('x'))
  else if LHandle = TypeInfo(NullBoolean) then
    AProp.SetValue(ASchema, TValue.From<NullBoolean>(True))
  else if LHandle = TypeInfo(NullInteger) then
    AProp.SetValue(ASchema, TValue.From<NullInteger>(1))
  else if LHandle = TypeInfo(NullDouble) then
    AProp.SetValue(ASchema, TValue.From<NullDouble>(1))
  else if LHandle = TypeInfo(TArray<string>) then
    AProp.SetValue(ASchema, TValue.From<TArray<string>>(['a']))

  // The raw JSON pass-through: through its setter, which takes ownership
  else if AProp.Name = 'JSONObject' then
    ASchema.SetJSONObject(TJSONObject.Create)

  else if AProp.PropertyType.IsInstance then
  begin
    LObj := AProp.GetValue(ASchema).AsObject;

    // Optional objects, nil until set: any instance counts
    if LObj = nil then
    begin
      if not AProp.IsWritable then
        Exit(False);
      LObj := AProp.PropertyType.GetMethod('Create').Invoke(AProp.PropertyType.AsInstance.MetaclassType, []).AsObject;
      AProp.SetValue(ASchema, LObj);
    end

    // Objects the schema creates: put something in them
    else if LObj is TOpenAPISchemas then
      TOpenAPISchemas(LObj).Add(TOpenAPISchema.Create)
    else if LObj is TOpenAPISchemaMap then
      TOpenAPISchemaMap(LObj).Add('a', TOpenAPISchema.Create)
    else if LObj is TOpenAPIEnum then
    begin
      LAny := TOpenAPIAny.Create;
      LAny.ValueFrom<string>('x');
      TOpenAPIEnum(LObj).Add(LAny);
    end
    else if LObj is TOpenAPIAny then
      TOpenAPIAny(LObj).ValueFrom<string>('x')
    else if LObj is TOpenAPIDiscriminator then
      TOpenAPIDiscriminator(LObj).PropertyName := 'kind'
    else if LObj is TOpenAPIExtensions then
      TOpenAPIExtensions(LObj).Add('x-a', NullString('x'))
    else if LObj is TOpenAPIReference then
      TOpenAPIReference(LObj).SetFullReference('#/components/schemas/Other')
    else if LObj is TJSONObject then
      TJSONObject(LObj).AddPair('k', 'v')
    else
      Result := False;
  end
  else
    Result := False;
end;

procedure TTestOpenAPISchemaIsEmpty.TestEveryPropertyMakesSchemaNotEmpty;
var
  LContext: TRttiContext;
  LProp: TRttiProperty;
  LSchema: TOpenAPISchema;
  LMissing: string;
  LUnhandled: string;
  LChecked: Integer;
begin
  LMissing := '';
  LUnhandled := '';
  LChecked := 0;

  for LProp in LContext.GetType(TOpenAPISchema).GetProperties do
  begin
    if (LProp.Visibility < mvPublic) or IsNotContent(LProp.Name) then
      Continue;

    LSchema := TOpenAPISchema.Create;
    try
      if not SetSomething(LSchema, LProp) then
        LUnhandled := LUnhandled + ' ' + LProp.Name + ' (' + LProp.PropertyType.Name + ')'
      else
      begin
        Inc(LChecked);
        if LSchema.IsEmpty then
          LMissing := LMissing + ' ' + LProp.Name;
      end;
    finally
      LSchema.Free;
    end;
  end;

  Assert.AreEqual('', LUnhandled, 'Properties of a type this test can''t set (teach SetSomething):' + LUnhandled);
  Assert.AreEqual('', LMissing, 'TOpenAPISchema.IsEmpty ignores:' + LMissing);
  // Sanity check that RTTI found the properties at all
  Assert.IsTrue(LChecked > 40, Format('Only %d properties checked', [LChecked]));
end;

procedure TTestOpenAPISchemaIsEmpty.TestFreshSchemaIsEmpty;
var
  LSchema: TOpenAPISchema;
begin
  LSchema := TOpenAPISchema.Create;
  try
    Assert.IsTrue(LSchema.IsEmpty);
  finally
    LSchema.Free;
  end;
end;

procedure TTestOpenAPISchemaIsEmpty.TestExtensionOnlySchemaIsKept;
const
  Doc = '{"openapi":"3.1.0","info":{"title":"t","version":"1"},"paths":{},' +
    '"components":{"schemas":{"S":{"properties":{"a":{"x-note":"keep me"}}}}}}';
var
  LDocument: TOpenAPIDocument;
begin
  // A schema whose only content is an "x-" extension was counted as empty, so the extension was lost on save
  LDocument := TOpenAPIIO.FromJSON(Doc);
  try
    Assert.Contains(TOpenAPIIO.ToJSONString(LDocument, False), '"x-note":"keep me"');
  finally
    LDocument.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestOpenAPISchemaIsEmpty);

end.
