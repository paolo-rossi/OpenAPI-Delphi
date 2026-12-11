{******************************************************************************}
{                                                                              }
{  Delphi OpenAPI 3 Generator                                                  }
{  Copyright (c) 2018 Paolo Rossi                                              }
{  https://github.com/paolo-rossi/delphi-openapi                               }
{                                                                              }
{  Licensed under the MIT license                                              }
{                                                                              }
{******************************************************************************}
unit OpenAPI.Tests.Ownership;

interface

uses
  System.SysUtils, System.Rtti, System.TypInfo, System.Classes, DUnitX.TestFramework,

  OpenAPI.IO,
  OpenAPI.Model.Base,
  OpenAPI.Model.Classes,
  OpenAPI.Model.Schema;

type
  /// <summary>
  ///   The ownership rule: a model object owns every object reachable through its properties. Assigning a property
  ///   frees the object it replaces, and freeing the parent frees the last one. Each check runs a create, assign and
  ///   free cycle twice and compares the memory allocated before and after the second run (the first one fills the
  ///   RTTI caches), so a leak fails the test
  /// </summary>
  [TestFixture]
  [Category('ownership')]
  TTestOpenAPIOwnership = class(TObject)
  private
    class function AllocatedBytes: NativeUInt; static;

    /// <summary>
    ///   Runs AProc twice and returns the bytes the second run left allocated
    /// </summary>
    class function LeakedBytes(const AProc: TProc): NativeInt; static;

    /// <summary>
    ///   A Create of AType without parameters, or with only enumerations (the nearest class that declares a Create
    ///   decides), or nil
    /// </summary>
    class function DefaultConstructor(AType: TRttiInstanceType): TRttiMethod; static;

    /// <summary>
    ///   Calls AConstructor, passing the first value of each enumeration parameter
    /// </summary>
    class function Construct(AConstructor: TRttiMethod; AType: TRttiInstanceType): TObject; static;
  public
    [Test]
    procedure TestEveryObjectPropertyOwnsItsValue;

    [Test]
    procedure TestLoadTwiceIntoOneDocument;

    [Test]
    procedure TestSameObjectIsKept;

    [Test]
    procedure TestNilFreesTheValue;

    [Test]
    procedure TestReplacedEagerField;

    [Test]
    procedure TestAddSecurityOAuth2WithFlows;
  end;

implementation

const
  Doc =
    '{"openapi":"3.1.0","info":{"title":"t","version":"1","contact":{"name":"c"},"license":{"name":"MIT"}},' +
    '"externalDocs":{"url":"https://docs"},"tags":[{"name":"a","externalDocs":{"url":"https://a"}}],' +
    '"paths":{"/a":{"get":{"externalDocs":{"url":"https://op"},"requestBody":{"content":{"application/json":{}}},' +
    '"responses":{"200":{"description":"ok","links":{"l":{"operationId":"x","server":{"url":"https://s"}}}}}}}},' +
    '"components":{"schemas":{"S":{"type":"array","items":{"type":"string"},"not":false,"contains":true,' +
    '"propertyNames":{"pattern":"^a"},"additionalProperties":false,"xml":{"name":"s"},' +
    '"externalDocs":{"url":"https://s"},"discriminator":{"propertyName":"k","mapping":{"a":"#/x"}}}},' +
    '"securitySchemes":{"o":{"type":"oauth2","flows":{"implicit":{"authorizationUrl":"https://a","scopes":{}}}}}}}';

{ TTestOpenAPIOwnership }

class function TTestOpenAPIOwnership.AllocatedBytes: NativeUInt;
var
  LState: TMemoryManagerState;
  LSmall: TSmallBlockTypeState;
begin
  {$WARN SYMBOL_PLATFORM OFF}
  GetMemoryManagerState(LState);
  {$WARN SYMBOL_PLATFORM ON}
  Result := LState.TotalAllocatedMediumBlockSize + LState.TotalAllocatedLargeBlockSize;
  for LSmall in LState.SmallBlockTypeStates do
    Inc(Result, LSmall.UseableBlockSize * LSmall.AllocatedBlockCount);
end;

class function TTestOpenAPIOwnership.LeakedBytes(const AProc: TProc): NativeInt;
var
  LBefore: NativeUInt;
begin
  AProc;
  LBefore := AllocatedBytes;
  AProc;
  Result := NativeInt(AllocatedBytes) - NativeInt(LBefore);
end;

class function TTestOpenAPIOwnership.DefaultConstructor(AType: TRttiInstanceType): TRttiMethod;
var
  LType: TRttiInstanceType;
  LMethod: TRttiMethod;
  LParameter: TRttiParameter;
  LDeclaresCreate: Boolean;
  LEnumsOnly: Boolean;
begin
  LType := AType;
  while Assigned(LType) do
  begin
    LDeclaresCreate := False;
    for LMethod in LType.GetDeclaredMethods do
      if LMethod.IsConstructor and SameText(LMethod.Name, 'Create') then
      begin
        LDeclaresCreate := True;
        LEnumsOnly := True;
        for LParameter in LMethod.GetParameters do
          if LParameter.ParamType.TypeKind <> tkEnumeration then
            LEnumsOnly := False;
        if LEnumsOnly then
          Exit(LMethod);
      end;
    // A class whose Create needs arguments isn't built here
    if LDeclaresCreate then
      Exit(nil);
    LType := LType.BaseType;
  end;
  Result := nil;
end;

class function TTestOpenAPIOwnership.Construct(AConstructor: TRttiMethod; AType: TRttiInstanceType): TObject;
var
  LArguments: TArray<TValue>;
  LParameters: TArray<TRttiParameter>;
  LIndex: Integer;
begin
  LParameters := AConstructor.GetParameters;
  SetLength(LArguments, Length(LParameters));
  for LIndex := 0 to High(LParameters) do
    LArguments[LIndex] := TValue.FromOrdinal(LParameters[LIndex].ParamType.Handle,
      GetTypeData(LParameters[LIndex].ParamType.Handle)^.MinValue);
  Result := AConstructor.Invoke(AType.MetaclassType, LArguments).AsObject;
end;

procedure TTestOpenAPIOwnership.TestEveryObjectPropertyOwnsItsValue;
var
  LContext: TRttiContext;
  LType: TRttiType;
  LClass: TRttiInstanceType;
  LProperty: TRttiProperty;
  LValueType: TRttiInstanceType;
  LCreate, LValueCreate: TRttiMethod;
  LLeaks: TStringList;
  LChecked: Integer;
  LLeaked: NativeInt;
begin
  LLeaks := TStringList.Create;
  try
    LChecked := 0;
    for LType in LContext.GetTypes do
    begin
      if not (LType is TRttiInstanceType) then
        Continue;
      LClass := TRttiInstanceType(LType);
      if not LClass.DeclaringUnitName.StartsWith('OpenAPI.Model.') then
        Continue;
      if not (LClass.MetaclassType.InheritsFrom(TOpenAPIModel) or LClass.Name.Contains('ExtensibleMap')) then
        Continue;
      LCreate := DefaultConstructor(LClass);
      if not Assigned(LCreate) then
        Continue;

      for LProperty in LClass.GetProperties do
      begin
        if not (LProperty.Visibility in [mvPublic, mvPublished]) or not LProperty.IsWritable or
          not LProperty.IsReadable or not LProperty.PropertyType.IsInstance then
          Continue;
        LValueType := LProperty.PropertyType.AsInstance;
        LValueCreate := DefaultConstructor(LValueType);
        if not Assigned(LValueCreate) then
          Continue;

        // Assign two new objects, the same one again, nil and a third one, then free the parent
        LLeaked := LeakedBytes(
          procedure
          var
            LParent: TObject;
            LValue: TValue;

            procedure Assign(AObject: TObject);
            begin
              TValue.Make(@AObject, LProperty.PropertyType.Handle, LValue);
              LProperty.SetValue(LParent, LValue);
            end;

          var
            LObject: TObject;
          begin
            LParent := Construct(LCreate, LClass);
            try
              Assign(Construct(LValueCreate, LValueType));
              LObject := Construct(LValueCreate, LValueType);
              Assign(LObject);
              Assign(LObject);
              Assign(nil);
              Assign(Construct(LValueCreate, LValueType));
            finally
              LParent.Free;
            end;
          end);

        Inc(LChecked);
        if LLeaked <> 0 then
          LLeaks.Add(Format('%s.%s: %d bytes', [LClass.Name, LProperty.Name, LLeaked]));
      end;
    end;

    // Every object property of the model: a guard against the check silently finding nothing
    Assert.IsTrue(LChecked >= 80, Format('Only %d properties checked', [LChecked]));
    Assert.AreEqual('', LLeaks.Text, Format('%d of %d properties leak', [LLeaks.Count, LChecked]));
  finally
    LLeaks.Free;
  end;
end;

procedure TTestOpenAPIOwnership.TestLoadTwiceIntoOneDocument;
var
  LLeaked: NativeInt;
begin
  LLeaked := LeakedBytes(
    procedure
    var
      LDocument: TOpenAPIDocument;
    begin
      LDocument := TOpenAPIDocument.Create(TOpenAPIVersion.v311);
      try
        TOpenAPIIO.LoadFromJSON(LDocument, Doc);
        TOpenAPIIO.LoadFromJSON(LDocument, Doc);
      finally
        LDocument.Free;
      end;
    end);
  Assert.AreEqual(NativeInt(0), LLeaked);
end;

procedure TTestOpenAPIOwnership.TestSameObjectIsKept;
var
  LSchema: TOpenAPISchema;
  LItems: TOpenAPISchema;
begin
  LSchema := TOpenAPISchema.Create;
  try
    LItems := TOpenAPISchema.Create;
    LItems.Type_ := 'string';
    LSchema.Items := LItems;
    LSchema.Items := LItems;
    Assert.AreSame(LItems, LSchema.Items);
    Assert.AreEqual('string', LSchema.Items.Type_.Value);
  finally
    LSchema.Free;
  end;
end;

procedure TTestOpenAPIOwnership.TestNilFreesTheValue;
var
  LLeaked: NativeInt;
begin
  LLeaked := LeakedBytes(
    procedure
    var
      LOperation: TOpenAPIOperation;
    begin
      LOperation := TOpenAPIOperation.Create;
      try
        LOperation.SetRequestBody('body');
        LOperation.RequestBody := nil;
        Assert.IsNull(LOperation.RequestBody);
      finally
        LOperation.Free;
      end;
    end);
  Assert.AreEqual(NativeInt(0), LLeaked);
end;

procedure TTestOpenAPIOwnership.TestReplacedEagerField;
var
  LLeaked: NativeInt;
begin
  // Info is created by the document's constructor: replacing it frees that one
  LLeaked := LeakedBytes(
    procedure
    var
      LDocument: TOpenAPIDocument;
      LInfo: TOpenAPIInfo;
    begin
      LDocument := TOpenAPIDocument.Create(TOpenAPIVersion.v311);
      try
        LInfo := TOpenAPIInfo.Create;
        LInfo.Title := 'New';
        LDocument.Info := LInfo;
        Assert.AreSame(LInfo, LDocument.Info);
      finally
        LDocument.Free;
      end;
    end);
  Assert.AreEqual(NativeInt(0), LLeaked);
end;

procedure TTestOpenAPIOwnership.TestAddSecurityOAuth2WithFlows;
var
  LLeaked: NativeInt;
begin
  // The overload taking the flows leaked the flows object the scheme had created
  LLeaked := LeakedBytes(
    procedure
    var
      LDocument: TOpenAPIDocument;
      LFlows: TOpenAPIOAuthFlows;
    begin
      LDocument := TOpenAPIDocument.Create(TOpenAPIVersion.v311);
      try
        LFlows := TOpenAPIOAuthFlows.Create;
        LFlows.ClientCredentials.TokenUrl := 'https://example.com/token';
        Assert.AreSame(LFlows, LDocument.Components.AddSecurityOAuth2('oauth', 'OAuth', LFlows).Flows);
      finally
        LDocument.Free;
      end;
    end);
  Assert.AreEqual(NativeInt(0), LLeaked);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestOpenAPIOwnership);

end.
