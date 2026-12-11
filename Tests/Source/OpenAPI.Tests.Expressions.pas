{******************************************************************************}
{                                                                              }
{  Delphi OpenAPI 3 Generator                                                  }
{  Copyright (c) 2018 Paolo Rossi                                              }
{  https://github.com/paolo-rossi/delphi-openapi                               }
{                                                                              }
{  Licensed under the MIT license                                              }
{                                                                              }
{******************************************************************************}
unit OpenAPI.Tests.Expressions;

interface

uses
  System.SysUtils, DUnitX.TestFramework,

  OpenAPI.Core.Exceptions,
  OpenAPI.Model.JsonPointer,
  OpenAPI.Model.Expressions;

type
  /// <summary>
  ///   TJSONPointer: RFC 6901 parsing and escaping
  /// </summary>
  [TestFixture]
  [Category('expressions')]
  TTestOpenAPIJSONPointer = class(TObject)
  public
    [Test]
    procedure TestParse;

    [Test]
    procedure TestEscapes;

    [Test]
    procedure TestNoURLDecoding;

    [Test]
    procedure TestRootAndEmptyToken;

    [Test]
    procedure TestInvalid;

    [Test]
    procedure TestParent;
  end;

  /// <summary>
  ///   TRuntimeExpression.Build: every kind of OpenAPI 3.1 runtime expression, and the malformed ones
  /// </summary>
  [TestFixture]
  [Category('expressions')]
  TTestOpenAPIRuntimeExpression = class(TObject)
  private
    /// <summary>
    ///   Builds AExpression, checks its class and that it's written back unchanged, and frees it
    /// </summary>
    procedure CheckBuild(const AExpression: string; AClass: TClass);
  public
    [Test]
    procedure TestSimpleExpressions;

    [Test]
    procedure TestRequestHeader;

    [Test]
    procedure TestResponseQueryAndPath;

    [Test]
    procedure TestBody;

    [Test]
    procedure TestBodyPointer;

    [Test]
    procedure TestComposite;

    [Test]
    [TestCase('Empty', '')]
    [TestCase('UnknownVariable', '$foo')]
    [TestCase('NoSource', '$request.')]
    [TestCase('UnknownSource', '$request.cookie.x')]
    [TestCase('EmptyHeader', '$request.header.')]
    [TestCase('BadHeader', '$request.header.a b')]
    [TestCase('EmptyQuery', '$response.query.')]
    [TestCase('BadPointer', '$request.body#user')]
    [TestCase('BadInComposite', 'http://x/{$request.nothing}')]
    procedure TestInvalid(const AExpression: string);
  end;

implementation

{ TTestOpenAPIJSONPointer }

procedure TTestOpenAPIJSONPointer.TestParse;
var
  LPointer: TJSONPointer;
begin
  LPointer := TJSONPointer.Create('/user/addresses/0');
  try
    Assert.AreEqual(3, Length(LPointer.Tokens));
    Assert.AreEqual('user', LPointer.Tokens[0]);
    Assert.AreEqual('0', LPointer.Tokens[2]);
    Assert.AreEqual('/user/addresses/0', LPointer.ToString);
  finally
    LPointer.Free;
  end;
end;

procedure TTestOpenAPIJSONPointer.TestEscapes;
var
  LPointer: TJSONPointer;
begin
  // RFC 6901: "~01" is the token "~1", not "/"
  LPointer := TJSONPointer.Create('/a~1b/m~0n/~01');
  try
    Assert.AreEqual('a/b', LPointer.Tokens[0]);
    Assert.AreEqual('m~n', LPointer.Tokens[1]);
    Assert.AreEqual('~1', LPointer.Tokens[2]);
    Assert.AreEqual('/a~1b/m~0n/~01', LPointer.ToString);
  finally
    LPointer.Free;
  end;

  LPointer := TJSONPointer.Create(['/pets/{id}', 'x~y']);
  try
    Assert.AreEqual('/~1pets~1{id}/x~0y', LPointer.ToString);
  finally
    LPointer.Free;
  end;
end;

procedure TTestOpenAPIJSONPointer.TestNoURLDecoding;
var
  LPointer: TJSONPointer;
begin
  // A plain pointer: "%25" and "+" are characters of the key, not URL escapes
  LPointer := TJSONPointer.Create('/100%25/a+b');
  try
    Assert.AreEqual('100%25', LPointer.Tokens[0]);
    Assert.AreEqual('a+b', LPointer.Tokens[1]);
  finally
    LPointer.Free;
  end;
end;

procedure TTestOpenAPIJSONPointer.TestRootAndEmptyToken;
var
  LPointer: TJSONPointer;
begin
  LPointer := TJSONPointer.Create('');
  try
    Assert.AreEqual(0, Length(LPointer.Tokens));
    Assert.AreEqual('', LPointer.ToString);
    Assert.IsNull(LPointer.ParentPointer);
  finally
    LPointer.Free;
  end;

  // "/" is the member whose key is the empty string
  LPointer := TJSONPointer.Create('/');
  try
    Assert.AreEqual(1, Length(LPointer.Tokens));
    Assert.AreEqual('', LPointer.Tokens[0]);
    Assert.AreEqual('/', LPointer.ToString);
  finally
    LPointer.Free;
  end;
end;

procedure TTestOpenAPIJSONPointer.TestInvalid;
begin
  Assert.WillRaise(
    procedure
    begin
      TJSONPointer.Create('user/id').Free;
    end, EOpenAPIException);
end;

procedure TTestOpenAPIJSONPointer.TestParent;
var
  LPointer: TJSONPointer;
  LParent: TJSONPointer;
begin
  LPointer := TJSONPointer.Create('/a/b~1c');
  try
    LParent := LPointer.ParentPointer;
    try
      Assert.AreEqual('/a', LParent.ToString);
    finally
      LParent.Free;
    end;
  finally
    LPointer.Free;
  end;
end;

{ TTestOpenAPIRuntimeExpression }

procedure TTestOpenAPIRuntimeExpression.CheckBuild(const AExpression: string; AClass: TClass);
var
  LExpression: TRuntimeExpression;
begin
  LExpression := TRuntimeExpression.Build(AExpression);
  try
    Assert.AreEqual(AClass, LExpression.ClassType, AExpression);
    Assert.AreEqual(AExpression, LExpression.Expression);
    Assert.AreEqual(AExpression, LExpression.ToString);
  finally
    LExpression.Free;
  end;
end;

procedure TTestOpenAPIRuntimeExpression.TestSimpleExpressions;
begin
  CheckBuild('$url', TURLExpression);
  CheckBuild('$method', TMethodExpression);
  CheckBuild('$statusCode', TStatusCodeExpression);
end;

procedure TTestOpenAPIRuntimeExpression.TestRequestHeader;
var
  LExpression: TRuntimeExpression;
  LSource: TSourceExpression;
begin
  CheckBuild('$request.header.X-Rate-Limit', TRequestExpression);

  LExpression := TRuntimeExpression.Build('$request.header.X-Rate-Limit');
  try
    LSource := TRequestExpression(LExpression).Source;
    Assert.IsTrue(LSource is THeaderExpression);
    Assert.AreEqual('X-Rate-Limit', THeaderExpression(LSource).Token);
  finally
    LExpression.Free;
  end;
end;

procedure TTestOpenAPIRuntimeExpression.TestResponseQueryAndPath;
var
  LExpression: TRuntimeExpression;
begin
  CheckBuild('$response.query.queryUrl', TResponseExpression);
  CheckBuild('$request.path.id', TRequestExpression);

  LExpression := TRuntimeExpression.Build('$request.path.id');
  try
    Assert.IsTrue(TRequestExpression(LExpression).Source is TPathExpression);
    Assert.AreEqual('id', TPathExpression(TRequestExpression(LExpression).Source).Name);
  finally
    LExpression.Free;
  end;

  LExpression := TRuntimeExpression.Build('$response.query.queryUrl');
  try
    Assert.AreEqual('queryUrl', TQueryExpression(TResponseExpression(LExpression).Source).Name);
  finally
    LExpression.Free;
  end;
end;

procedure TTestOpenAPIRuntimeExpression.TestBody;
var
  LExpression: TRuntimeExpression;
  LBody: TBodyExpression;
begin
  CheckBuild('$request.body', TRequestExpression);

  LExpression := TRuntimeExpression.Build('$request.body');
  try
    LBody := TRequestExpression(LExpression).Source as TBodyExpression;
    Assert.IsFalse(LBody.HasPointer);
    Assert.AreEqual('', LBody.Fragment);
  finally
    LExpression.Free;
  end;
end;

procedure TTestOpenAPIRuntimeExpression.TestBodyPointer;
var
  LExpression: TRuntimeExpression;
  LBody: TBodyExpression;
begin
  CheckBuild('$response.body#/status', TResponseExpression);
  CheckBuild('$request.body#/a~1b/0', TRequestExpression);
  // "#" with an empty pointer: the whole body
  CheckBuild('$request.body#', TRequestExpression);

  LExpression := TRuntimeExpression.Build('$request.body#/user/uuid');
  try
    LBody := TRequestExpression(LExpression).Source as TBodyExpression;
    Assert.IsTrue(LBody.HasPointer);
    Assert.AreEqual('/user/uuid', LBody.Fragment);
  finally
    LExpression.Free;
  end;
end;

procedure TTestOpenAPIRuntimeExpression.TestComposite;
var
  LExpression: TRuntimeExpression;
  LComposite: TCompositeExpression;
begin
  CheckBuild('{$request.body#/callbackUrl}/data?id={$request.query.id}', TCompositeExpression);
  CheckBuild('http://example.com', TCompositeExpression);

  LExpression := TRuntimeExpression.Build('{$request.body#/callbackUrl}/data?id={$request.query.id}&m={$method}');
  try
    LComposite := LExpression as TCompositeExpression;
    Assert.AreEqual(3, LComposite.ContainedExpressions.Count);
    Assert.AreEqual('$request.body#/callbackUrl', LComposite.ContainedExpressions[0].Expression);
    Assert.AreEqual('$request.query.id', LComposite.ContainedExpressions[1].Expression);
    Assert.IsTrue(LComposite.ContainedExpressions[2] is TMethodExpression);
  finally
    LExpression.Free;
  end;
end;

procedure TTestOpenAPIRuntimeExpression.TestInvalid(const AExpression: string);
begin
  Assert.WillRaise(
    procedure
    begin
      TRuntimeExpression.Build(AExpression).Free;
    end, EOpenAPIException);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestOpenAPIJSONPointer);
  TDUnitX.RegisterTestFixture(TTestOpenAPIRuntimeExpression);

end.
