{******************************************************************************}
{                                                                              }
{  Delphi OpenAPI 3 Generator                                                  }
{  Copyright (c) 2018 Paolo Rossi                                              }
{  https://github.com/paolo-rossi/delphi-openapi                               }
{                                                                              }
{  Licensed under the MIT license                                              }
{                                                                              }
{******************************************************************************}
unit OpenAPI.Tests.DocumentIO;

interface

uses
  System.SysUtils, System.IOUtils, System.JSON, DUnitX.TestFramework,

  OpenAPI.Core.Exceptions,
  OpenAPI.Core.Upgrade,
  OpenAPI.IO,
  OpenAPI.Model.Classes,

  OpenAPI.Tests.Utils;

type
  /// <summary>
  ///   TOpenAPIIO (FromJSON, FromFile, LoadFromJSON, TryLoadFromJSON, ToJSON, ToJSONString, SaveToFile): no Neon code
  ///   needed by the caller, errors reported instead of only logged
  /// </summary>
  [TestFixture]
  [Category('io')]
  TTestOpenAPIDocumentIO = class(TObject)
  private
    FFileName: string;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;

    [Test]
    procedure TestFromJSONRoundTrip;

    [Test]
    procedure TestToJSONStringPrettyAndCompact;

    [Test]
    procedure TestFromJSONUpgrades30;

    [Test]
    procedure TestLoadErrorsRaiseWithList;

    [Test]
    procedure TestTryLoadReturnsErrors;

    [Test]
    procedure TestTryLoadValidDocument;

    [Test]
    procedure TestNotAnObjectRaises;

    [Test]
    procedure TestSaveAndLoadFileUTF8;

    [Test]
    procedure TestLoadFileWithBOM;

    [Test]
    procedure TestSameOutputAsNeonConfig;
  end;

implementation

const
  Doc31 = '{"openapi":"3.1.0","info":{"title":"Pets","version":"1"},"paths":{"/pets":{"get":{' +
    '"responses":{"200":{"description":"ok"}}}}},"components":{"schemas":{"Pet":{"type":"object",' +
    '"properties":{"name":{"type":"string"}},"additionalProperties":false}}}}';

  // A boolean exclusiveMaximum in a 3.1 document: logged by Neon, and the member left unset
  DocWithError = '{"openapi":"3.1.0","info":{"title":"t","version":"1"},"paths":{},' +
    '"components":{"schemas":{"S":{"type":"number","maximum":1,"exclusiveMaximum":true}}}}';

{ TTestOpenAPIDocumentIO }

procedure TTestOpenAPIDocumentIO.Setup;
begin
  FFileName := TPath.Combine(TPath.GetTempPath, TPath.GetGUIDFileName + '.json');
end;

procedure TTestOpenAPIDocumentIO.TearDown;
begin
  if TFile.Exists(FFileName) then
    TFile.Delete(FFileName);
end;

procedure TTestOpenAPIDocumentIO.TestFromJSONRoundTrip;
var
  LDocument: TOpenAPIDocument;
  LExpected: TJSONValue;
  LOut: TJSONObject;
begin
  LDocument := TOpenAPIIO.FromJSON(Doc31);
  try
    Assert.AreEqual('Pets', LDocument.Info.Title);

    LOut := TOpenAPIIO.ToJSON(LDocument);
    LExpected := TJSONObject.ParseJSONValue(Doc31);
    try
      Assert.IsTrue(TOpenAPITestUtils.SameJSON(LExpected, LOut), LOut.ToJSON);
    finally
      LExpected.Free;
      LOut.Free;
    end;
  finally
    LDocument.Free;
  end;
end;

procedure TTestOpenAPIDocumentIO.TestToJSONStringPrettyAndCompact;
var
  LDocument: TOpenAPIDocument;
  LPretty: string;
  LCompact: string;
begin
  LDocument := TOpenAPIIO.FromJSON(Doc31);
  try
    LPretty := TOpenAPIIO.ToJSONString(LDocument);
    LCompact := TOpenAPIIO.ToJSONString(LDocument, False);

    Assert.IsTrue(LPretty.Contains(sLineBreak), 'Pretty output has no line breaks');
    Assert.IsFalse(LCompact.Contains(#10), 'Compact output has line breaks');
    Assert.AreEqual(LCompact, TOpenAPIIO.ToJSONString(LDocument, False));
  finally
    LDocument.Free;
  end;
end;

procedure TTestOpenAPIDocumentIO.TestFromJSONUpgrades30;
var
  LDocument: TOpenAPIDocument;
begin
  LDocument := TOpenAPIIO.FromJSON('{"openapi":"3.0.3","info":{"title":"t","version":"1"},"paths":{},' +
    '"components":{"schemas":{"S":{"type":"string","nullable":true}}}}');
  try
    Assert.AreEqual(TOpenAPIUpgrader.TargetVersion, LDocument.Openapi);
    Assert.AreEqual(2, Length(LDocument.Components.Schemas['S'].Types));
  finally
    LDocument.Free;
  end;
end;

procedure TTestOpenAPIDocumentIO.TestLoadErrorsRaiseWithList;
var
  LDocument: TOpenAPIDocument;
  LRaised: Boolean;
begin
  LDocument := TOpenAPITestUtils.NewDocument;
  try
    LRaised := False;
    try
      TOpenAPIIO.LoadFromJSON(LDocument, DocWithError);
    except
      on E: EOpenAPILoadException do
      begin
        LRaised := True;
        Assert.AreEqual(1, Length(E.Errors), string.Join(' | ', E.Errors));
        Assert.IsTrue(E.Errors[0].Contains('ExclusiveMaximum'), E.Errors[0]);
      end;
    end;
    Assert.IsTrue(LRaised, 'EOpenAPILoadException expected');

    // The rest of the document is loaded anyway
    Assert.AreEqual(1.0, LDocument.Components.Schemas['S'].Maximum.Value, 0.0001);
  finally
    LDocument.Free;
  end;
end;

procedure TTestOpenAPIDocumentIO.TestTryLoadReturnsErrors;
var
  LDocument: TOpenAPIDocument;
  LErrors: TArray<string>;
begin
  LDocument := TOpenAPITestUtils.NewDocument;
  try
    Assert.IsFalse(TOpenAPIIO.TryLoadFromJSON(LDocument, DocWithError, LErrors));
    Assert.AreEqual(1, Length(LErrors));

    Assert.IsFalse(TOpenAPIIO.TryLoadFromJSON(LDocument, 'not json', LErrors));
    Assert.AreEqual(1, Length(LErrors));
  finally
    LDocument.Free;
  end;
end;

procedure TTestOpenAPIDocumentIO.TestTryLoadValidDocument;
var
  LDocument: TOpenAPIDocument;
  LErrors: TArray<string>;
begin
  LDocument := TOpenAPITestUtils.NewDocument;
  try
    Assert.IsTrue(TOpenAPIIO.TryLoadFromJSON(LDocument, Doc31, LErrors), string.Join(' | ', LErrors));
    Assert.AreEqual(0, Length(LErrors));
    Assert.AreEqual('Pets', LDocument.Info.Title);
  finally
    LDocument.Free;
  end;
end;

procedure TTestOpenAPIDocumentIO.TestNotAnObjectRaises;
begin
  Assert.WillRaise(
    procedure
    begin
      TOpenAPIIO.FromJSON('[1, 2]').Free;
    end, EOpenAPIException);

  Assert.WillRaise(
    procedure
    begin
      TOpenAPIIO.FromJSON('{ broken').Free;
    end, EOpenAPIException);
end;

procedure TTestOpenAPIDocumentIO.TestSaveAndLoadFileUTF8;
var
  LDocument: TOpenAPIDocument;
  LLoaded: TOpenAPIDocument;
  LTitle: string;
  LBytes: TBytes;
begin
  // Non-ASCII text (written as code points: see the coding rules) must survive the file round-trip
  LTitle := 'Caff' + #$00E8 + ' ' + #$20AC;

  LDocument := TOpenAPIIO.FromJSON(Doc31);
  try
    LDocument.Info.Title := LTitle;
    TOpenAPIIO.SaveToFile(LDocument, FFileName);
  finally
    LDocument.Free;
  end;

  LBytes := TFile.ReadAllBytes(FFileName);
  Assert.IsTrue(Length(LBytes) > 3);
  Assert.IsFalse((LBytes[0] = $EF) and (LBytes[1] = $BB) and (LBytes[2] = $BF), 'The file starts with a BOM');

  LLoaded := TOpenAPIIO.FromFile(FFileName);
  try
    Assert.AreEqual(LTitle, LLoaded.Info.Title);
  finally
    LLoaded.Free;
  end;
end;

procedure TTestOpenAPIDocumentIO.TestLoadFileWithBOM;
var
  LDocument: TOpenAPIDocument;
begin
  TFile.WriteAllBytes(FFileName, TBytes.Create($EF, $BB, $BF) + TEncoding.UTF8.GetBytes(Doc31));

  LDocument := TOpenAPIIO.FromFile(FFileName);
  try
    Assert.AreEqual('Pets', LDocument.Info.Title);
  finally
    LDocument.Free;
  end;
end;

procedure TTestOpenAPIDocumentIO.TestSameOutputAsNeonConfig;
var
  LDocument: TOpenAPIDocument;
begin
  // The facade and the explicit Neon calls (GetNeonConfig) give the same JSON
  LDocument := TOpenAPIIO.FromJSON(Doc31);
  try
    Assert.AreEqual(TOpenAPITestUtils.SerializeDocument(LDocument), TOpenAPIIO.ToJSONString(LDocument));
  finally
    LDocument.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestOpenAPIDocumentIO);

end.
