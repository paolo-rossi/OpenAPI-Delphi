{******************************************************************************}
{                                                                              }
{  Delphi OpenAPI 3 Generator                                                  }
{  Copyright (c) 2018 Paolo Rossi                                              }
{  https://github.com/paolo-rossi/delphi-openapi                               }
{                                                                              }
{  Licensed under the MIT license                                              }
{                                                                              }
{******************************************************************************}
unit OpenAPI.Tests.SchemaGenerator;

interface

uses
  System.SysUtils, DUnitX.TestFramework,

  Neon.Core.Persistence,

  OpenAPI.Core.Exceptions,
  OpenAPI.IO,
  OpenAPI.Model.Classes,
  OpenAPI.Model.Schema,
  OpenAPI.Neon.Schema;

type
  TGenAddress = class
  private
    FStreet: string;
    FCity: string;
  public
    property Street: string read FStreet write FStreet;
    property City: string read FCity write FCity;
  end;

  TGenCustomer = class
  private
    FFirstName: string;
    FAge: Integer;
    FAddress: TGenAddress;
  public
    property FirstName: string read FFirstName write FFirstName;
    property Age: Integer read FAge write FAge;
    property Address: TGenAddress read FAddress write FAddress;
  end;

  /// <summary>
  ///   Refers to itself: Neon describes it in "$defs"
  /// </summary>
  TGenNode = class
  private
    FName: string;
    FNext: TGenNode;
  public
    property Name: string read FName write FName;
    property Next: TGenNode read FNext write FNext;
  end;

  TGenTree = class
  private
    FTitle: string;
    FRoot: TGenNode;
  public
    property Title: string read FTitle write FTitle;
    property Root: TGenNode read FRoot write FRoot;
  end;

  /// <summary>
  ///   TOpenAPISchemaGenerator: schemas built from Delphi types are read into the model, and types that refer to
  ///   themselves become component schemas referenced as "#/components/schemas/..."
  /// </summary>
  [TestFixture]
  [Category('schema')]
  TTestOpenAPISchemaGenerator = class(TObject)
  private
    FDocument: TOpenAPIDocument;

    /// <summary>
    ///   The document as compact JSON
    /// </summary>
    function Output: string;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;

    [Test]
    procedure TestClassFillsModel;

    [Test]
    procedure TestAddClassAddsComponent;

    [Test]
    procedure TestAddClassReplaces;

    [Test]
    procedure TestSelfReferencingComponent;

    [Test]
    procedure TestSelfReferencingNestedType;

    [Test]
    procedure TestSelfReferencingInline;

    [Test]
    procedure TestSelfReferencingNeedsComponents;

    [Test]
    procedure TestConfigurationIsUsed;

    [Test]
    procedure TestGeneratedDocumentRoundTrip;

    [Test]
    procedure TestLoadJSON;
  end;

implementation

{ TTestOpenAPISchemaGenerator }

procedure TTestOpenAPISchemaGenerator.Setup;
begin
  FDocument := TOpenAPIDocument.Create(TOpenAPIVersion.v311);
  FDocument.Info.Title := 't';
  FDocument.Info.Version := '1';
end;

procedure TTestOpenAPISchemaGenerator.TearDown;
begin
  FreeAndNil(FDocument);
end;

function TTestOpenAPISchemaGenerator.Output: string;
begin
  Result := TOpenAPIIO.ToJSONString(FDocument, False);
end;

procedure TTestOpenAPISchemaGenerator.TestClassFillsModel;
var
  LSchema: TOpenAPISchema;
begin
  LSchema := FDocument.Components.AddSchema('Inline');
  TOpenAPISchemaGenerator.FillFromClass(LSchema, TGenCustomer, nil);

  // The model is filled, not hidden in raw JSON
  Assert.AreEqual(3, LSchema.Properties.Count, Output);
  Assert.IsTrue(LSchema.Properties.ContainsKey('firstName'), Output);
  Assert.IsTrue(LSchema.Properties.ContainsKey('age'), Output);
  // A nested class that doesn't refer to itself is written inline
  Assert.IsTrue(LSchema.Properties['address'].Properties.ContainsKey('street'), Output);
  Assert.DoesNotContain(Output, '$defs');
  Assert.DoesNotContain(Output, '$schema');
end;

procedure TTestOpenAPISchemaGenerator.TestAddClassAddsComponent;
var
  LSchema: TOpenAPISchema;
begin
  LSchema := TOpenAPISchemaGenerator.AddClass(FDocument.Components, 'Customer', TGenCustomer);

  Assert.AreSame(LSchema, FDocument.Components.Schemas['Customer']);
  Assert.AreEqual(1, FDocument.Components.Schemas.Count);
  Assert.AreEqual(3, LSchema.Properties.Count, Output);
end;

procedure TTestOpenAPISchemaGenerator.TestAddClassReplaces;
var
  LSchema: TOpenAPISchema;
begin
  FDocument.Components.AddSchema('Customer').Description := 'old';

  LSchema := TOpenAPISchemaGenerator.AddClass(FDocument.Components, 'Customer', TGenCustomer);
  Assert.IsTrue(LSchema.Description.IsNull, 'The old schema was merged, not replaced');
end;

procedure TTestOpenAPISchemaGenerator.TestSelfReferencingComponent;
var
  LOut: string;
begin
  TOpenAPISchemaGenerator.AddClass(FDocument.Components, 'Node', TGenNode);

  LOut := Output;
  // One component: the definition Neon made for TGenNode is the component itself
  Assert.AreEqual(1, FDocument.Components.Schemas.Count, LOut);
  Assert.Contains(LOut, '"next":{"$ref":"#/components/schemas/Node"}');
  Assert.DoesNotContain(LOut, '$defs');
end;

procedure TTestOpenAPISchemaGenerator.TestSelfReferencingNestedType;
var
  LOut: string;
begin
  TOpenAPISchemaGenerator.AddClass(FDocument.Components, 'Tree', TGenTree);

  LOut := Output;
  Assert.IsTrue(FDocument.Components.Schemas.ContainsKey('TGenNode'), LOut);
  Assert.Contains(LOut, '"root":{"$ref":"#/components/schemas/TGenNode"}');
  Assert.Contains(LOut, '"next":{"$ref":"#/components/schemas/TGenNode"}');
  Assert.DoesNotContain(LOut, '$defs');
end;

procedure TTestOpenAPISchemaGenerator.TestSelfReferencingInline;
var
  LOperation: TOpenAPIOperation;
  LOut: string;
begin
  LOperation := FDocument.AddPath('/nodes').AddOperation(TOperationType.Get);
  TOpenAPISchemaGenerator.FillFromClass(LOperation.AddParameter('node', TParameterLocation.Query).Schema, TGenNode,
    FDocument.Components);

  LOut := Output;
  Assert.IsTrue(FDocument.Components.Schemas.ContainsKey('TGenNode'), LOut);
  Assert.Contains(LOut, '"schema":{"$ref":"#/components/schemas/TGenNode"}');
  Assert.DoesNotContain(LOut, '$defs');
end;

procedure TTestOpenAPISchemaGenerator.TestSelfReferencingNeedsComponents;
var
  LSchema: TOpenAPISchema;
begin
  LSchema := TOpenAPISchema.Create;
  try
    Assert.WillRaise(
      procedure
      begin
        TOpenAPISchemaGenerator.FillFromClass(LSchema, TGenTree, nil);
      end, EOpenAPIException);
  finally
    LSchema.Free;
  end;
end;

procedure TTestOpenAPISchemaGenerator.TestConfigurationIsUsed;
var
  LSchema: TOpenAPISchema;
begin
  // The schema describes the JSON the application writes, so it follows the application's configuration
  LSchema := TOpenAPISchemaGenerator.AddClass(FDocument.Components, 'Customer', TGenCustomer,
    TNeonConfiguration.Snake);
  Assert.IsTrue(LSchema.Properties.ContainsKey('first_name'), Output);
end;

procedure TTestOpenAPISchemaGenerator.TestGeneratedDocumentRoundTrip;
var
  LFirst: string;
  LLoaded: TOpenAPIDocument;
begin
  TOpenAPISchemaGenerator.AddClass(FDocument.Components, 'Tree', TGenTree);
  LFirst := Output;

  LLoaded := TOpenAPIIO.FromJSON(LFirst);
  try
    Assert.AreEqual(LFirst, TOpenAPIIO.ToJSONString(LLoaded, False));
  finally
    LLoaded.Free;
  end;
end;

procedure TTestOpenAPISchemaGenerator.TestLoadJSON;
var
  LSchema: TOpenAPISchema;
begin
  LSchema := TOpenAPISchema.Create;
  try
    TOpenAPISchemaGenerator.LoadJSON(LSchema, '{"type":"string","minLength":2}');
    Assert.AreEqual('string', LSchema.Type_.Value);
    Assert.AreEqual(2, LSchema.MinLength.Value);

    Assert.WillRaise(
      procedure
      begin
        TOpenAPISchemaGenerator.LoadJSON(LSchema, '{ broken');
      end, EOpenAPIException);
  finally
    LSchema.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestOpenAPISchemaGenerator);

end.
