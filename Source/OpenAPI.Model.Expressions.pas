{******************************************************************************}
{                                                                              }
{  Delphi OpenAPI 3 Generator                                                  }
{  Copyright (c) 2018 Paolo Rossi                                              }
{  https://github.com/paolo-rossi/delphi-openapi                               }
{                                                                              }
{  Licensed under the MIT license                                              }
{                                                                              }
{******************************************************************************}
unit OpenAPI.Model.Expressions;

interface

uses
  System.SysUtils, System.Generics.Collections,

  OpenAPI.Model.JsonPointer;

type
  /// <summary>
  ///   An OpenAPI runtime expression, as used by callback keys and link parameters: "$url", "$method",
  ///   "$statusCode", "$request.&lt;source&gt;" or "$response.&lt;source&gt;", where the source is "header.&lt;token&gt;",
  ///   "query.&lt;name&gt;", "path.&lt;name&gt;" or "body" with an optional JSON Pointer ("body#/user/id"). A string
  ///   that doesn't start with "$" is a template with expressions in braces ("{$request.body#/url}/data")
  /// </summary>
  TRuntimeExpression = class abstract
  public const
    PREFIX = '$';
  protected
    function GetExpression: string; virtual; abstract;
  public
    /// <summary>
    ///   Parses AExpression. The caller owns the result. Raises EOpenAPIException when the expression is malformed
    /// </summary>
    class function Build(const AExpression: string): TRuntimeExpression; virtual;

    /// <summary>
    ///   The expression as text: Build(Expression) gives an equal expression
    /// </summary>
    function ToString: string; override;

    property Expression: string read GetExpression;
  end;

  TRuntimeExpressions = class(TObjectList<TRuntimeExpression>)
  end;

  TRuntimeExpressionMap = class(TObjectDictionary<string, TRuntimeExpression>)
  end;

  /// <summary>
  ///   A string with runtime expressions in braces, e.g. the callback key "{$request.body#/callbackUrl}/data". The
  ///   text outside the braces is kept as it is
  /// </summary>
  TCompositeExpression = class(TRuntimeExpression)
  private
    FTemplate: string;
    FContainedExpressions: TRuntimeExpressions;
  protected
    function GetExpression: string; override;
  public
    /// <summary>
    ///   Parses the expressions in braces of ATemplate. Raises EOpenAPIException when one of them is malformed
    /// </summary>
    constructor Create(const ATemplate: string);

    destructor Destroy; override;

    /// <summary>
    ///   The expressions in braces, in order (owned)
    /// </summary>
    property ContainedExpressions: TRuntimeExpressions read FContainedExpressions;
  end;

  /// <summary>
  ///   Where a "$request." or "$response." expression reads from: a header, a query or path parameter, or the body
  /// </summary>
  TSourceExpression = class abstract(TRuntimeExpression)
  protected
    FValue: string;
  public
    constructor Create(const AValue: string);

    /// <summary>
    ///   Parses a source ("header.X-Rate", "query.id", "path.id", "body", "body#/id"). The caller owns the result.
    ///   Raises EOpenAPIException when it's malformed
    /// </summary>
    class function Build(const AExpression: string): TSourceExpression; reintroduce;
  end;

  TURLExpression = class sealed(TRuntimeExpression)
  public const
    URL = '$url';
  protected
    function GetExpression: string; override;
  end;

  TMethodExpression = class sealed(TRuntimeExpression)
  public const
    METHOD = '$method';
  protected
    function GetExpression: string; override;
  end;

  TStatusCodeExpression = class sealed(TRuntimeExpression)
  public const
    STATUSCODE = '$statusCode';
  protected
    function GetExpression: string; override;
  end;

  /// <summary>
  ///   "$request." followed by a source
  /// </summary>
  TRequestExpression = class sealed(TRuntimeExpression)
  public const
    REQUEST = '$request.';
  private
    FSource: TSourceExpression;
  protected
    function GetExpression: string; override;
  public
    /// <summary>
    ///   Takes ownership of ASource (not nil)
    /// </summary>
    constructor Create(ASource: TSourceExpression);

    destructor Destroy; override;

    property Source: TSourceExpression read FSource;
  end;

  /// <summary>
  ///   "$response." followed by a source
  /// </summary>
  TResponseExpression = class sealed(TRuntimeExpression)
  public const
    RESPONSE = '$response.';
  private
    FSource: TSourceExpression;
  protected
    function GetExpression: string; override;
  public
    /// <summary>
    ///   Takes ownership of ASource (not nil)
    /// </summary>
    constructor Create(ASource: TSourceExpression);

    destructor Destroy; override;

    property Source: TSourceExpression read FSource;
  end;

  /// <summary>
  ///   "body", the whole body, or "body#" followed by a JSON Pointer into it ("body#/user/id")
  /// </summary>
  TBodyExpression = class sealed(TSourceExpression)
  public const
    BODY = 'body';
    POINTER_PREFIX = '#';
  private
    FHasPointer: Boolean;
  protected
    function GetExpression: string; override;
  public
    /// <summary>
    ///   The whole body ("body")
    /// </summary>
    constructor Create; overload;

    /// <summary>
    ///   The part of the body APointer points to ("body#/user/id"). APointer is copied, not owned
    /// </summary>
    constructor Create(APointer: TJSONPointer); overload;

    /// <summary>
    ///   True when the expression has a "#" and a JSON Pointer
    /// </summary>
    property HasPointer: Boolean read FHasPointer;

    /// <summary>
    ///   The JSON Pointer as text ("/user/id"), empty without one
    /// </summary>
    property Fragment: string read FValue;
  end;

  /// <summary>
  ///   "header." followed by a header name (an HTTP token, case-insensitive)
  /// </summary>
  THeaderExpression = class sealed(TSourceExpression)
  public const
    HEADER = 'header.';
  protected
    function GetExpression: string; override;
  public
    /// <summary>
    ///   Raises EOpenAPIException when AToken isn't a valid HTTP token
    /// </summary>
    constructor Create(const AToken: string);

    property Token: string read FValue;
  end;

  /// <summary>
  ///   "query." followed by the name of a query parameter
  /// </summary>
  TQueryExpression = class sealed(TSourceExpression)
  public const
    QUERY = 'query.';
  protected
    function GetExpression: string; override;
  public
    /// <summary>
    ///   Raises EOpenAPIException when AName is empty
    /// </summary>
    constructor Create(const AName: string);

    property Name: string read FValue;
  end;

  /// <summary>
  ///   "path." followed by the name of a path parameter
  /// </summary>
  TPathExpression = class sealed(TSourceExpression)
  public const
    PATH = 'path.';
  protected
    function GetExpression: string; override;
  public
    /// <summary>
    ///   Raises EOpenAPIException when AName is empty
    /// </summary>
    constructor Create(const AName: string);

    property Name: string read FValue;
  end;

implementation

uses
  System.RegularExpressions,

  OpenAPI.Core.Exceptions;

{ TRuntimeExpression }

class function TRuntimeExpression.Build(const AExpression: string): TRuntimeExpression;
begin
  if AExpression.IsEmpty then
    raise EOpenAPIException.Create('The runtime expression is empty');

  if not AExpression.StartsWith(PREFIX) then
    Exit(TCompositeExpression.Create(AExpression));

  if AExpression = TURLExpression.URL then
    Exit(TURLExpression.Create);

  if AExpression = TMethodExpression.METHOD then
    Exit(TMethodExpression.Create);

  if AExpression = TStatusCodeExpression.STATUSCODE then
    Exit(TStatusCodeExpression.Create);

  if AExpression.StartsWith(TRequestExpression.REQUEST) then
    Exit(TRequestExpression.Create(TSourceExpression.Build(AExpression.Substring(TRequestExpression.REQUEST.Length))));

  if AExpression.StartsWith(TResponseExpression.RESPONSE) then
    Exit(TResponseExpression.Create(
      TSourceExpression.Build(AExpression.Substring(TResponseExpression.RESPONSE.Length))));

  raise EOpenAPIException.CreateFmt('Invalid runtime expression: %s', [AExpression]);
end;

function TRuntimeExpression.ToString: string;
begin
  Result := Expression;
end;

{ TCompositeExpression }

constructor TCompositeExpression.Create(const ATemplate: string);
var
  LMatch: TMatch;
begin
  inherited Create;
  FTemplate := ATemplate;
  FContainedExpressions := TRuntimeExpressions.Create(True);

  for LMatch in TRegEx.Matches(ATemplate, '\{(\$[^}]*)\}') do
    FContainedExpressions.Add(TRuntimeExpression.Build(LMatch.Groups[1].Value));
end;

destructor TCompositeExpression.Destroy;
begin
  FContainedExpressions.Free;
  inherited;
end;

function TCompositeExpression.GetExpression: string;
begin
  Result := FTemplate;
end;

{ TSourceExpression }

constructor TSourceExpression.Create(const AValue: string);
begin
  inherited Create;
  FValue := AValue;
end;

class function TSourceExpression.Build(const AExpression: string): TSourceExpression;
var
  LPointer: TJSONPointer;
begin
  if AExpression.StartsWith(THeaderExpression.HEADER) then
    Exit(THeaderExpression.Create(AExpression.Substring(THeaderExpression.HEADER.Length)));

  if AExpression.StartsWith(TQueryExpression.QUERY) then
    Exit(TQueryExpression.Create(AExpression.Substring(TQueryExpression.QUERY.Length)));

  if AExpression.StartsWith(TPathExpression.PATH) then
    Exit(TPathExpression.Create(AExpression.Substring(TPathExpression.PATH.Length)));

  if AExpression = TBodyExpression.BODY then
    Exit(TBodyExpression.Create);

  if AExpression.StartsWith(TBodyExpression.BODY + TBodyExpression.POINTER_PREFIX) then
  begin
    LPointer := TJSONPointer.Create(AExpression.Substring(Length(TBodyExpression.BODY + TBodyExpression.POINTER_PREFIX)));
    try
      Exit(TBodyExpression.Create(LPointer));
    finally
      LPointer.Free;
    end;
  end;

  raise EOpenAPIException.CreateFmt('Invalid source in a runtime expression: %s', [AExpression]);
end;

{ TURLExpression }

function TURLExpression.GetExpression: string;
begin
  Result := URL;
end;

{ TMethodExpression }

function TMethodExpression.GetExpression: string;
begin
  Result := METHOD;
end;

{ TStatusCodeExpression }

function TStatusCodeExpression.GetExpression: string;
begin
  Result := STATUSCODE;
end;

{ TRequestExpression }

constructor TRequestExpression.Create(ASource: TSourceExpression);
begin
  inherited Create;
  if not Assigned(ASource) then
    raise EOpenAPIException.Create('A request expression needs a source');
  FSource := ASource;
end;

destructor TRequestExpression.Destroy;
begin
  FSource.Free;
  inherited;
end;

function TRequestExpression.GetExpression: string;
begin
  Result := REQUEST + FSource.Expression;
end;

{ TResponseExpression }

constructor TResponseExpression.Create(ASource: TSourceExpression);
begin
  inherited Create;
  if not Assigned(ASource) then
    raise EOpenAPIException.Create('A response expression needs a source');
  FSource := ASource;
end;

destructor TResponseExpression.Destroy;
begin
  FSource.Free;
  inherited;
end;

function TResponseExpression.GetExpression: string;
begin
  Result := RESPONSE + FSource.Expression;
end;

{ TBodyExpression }

constructor TBodyExpression.Create;
begin
  inherited Create('');
end;

constructor TBodyExpression.Create(APointer: TJSONPointer);
begin
  if not Assigned(APointer) then
    raise EOpenAPIException.Create('The JSON Pointer of a body expression is nil');

  inherited Create(APointer.ToString);
  FHasPointer := True;
end;

function TBodyExpression.GetExpression: string;
begin
  if FHasPointer then
    Result := BODY + POINTER_PREFIX + FValue
  else
    Result := BODY;
end;

{ THeaderExpression }

constructor THeaderExpression.Create(const AToken: string);
begin
  // RFC 7230 token: the characters allowed in a header name
  if not TRegEx.IsMatch(AToken, '^[!#$%&''*+\-.^_`|~0-9A-Za-z]+$') then
    raise EOpenAPIException.CreateFmt('Invalid header name in a runtime expression: "%s"', [AToken]);

  inherited Create(AToken);
end;

function THeaderExpression.GetExpression: string;
begin
  Result := HEADER + FValue;
end;

{ TQueryExpression }

constructor TQueryExpression.Create(const AName: string);
begin
  if AName.IsEmpty then
    raise EOpenAPIException.Create('A query expression needs a parameter name');

  inherited Create(AName);
end;

function TQueryExpression.GetExpression: string;
begin
  Result := QUERY + FValue;
end;

{ TPathExpression }

constructor TPathExpression.Create(const AName: string);
begin
  if AName.IsEmpty then
    raise EOpenAPIException.Create('A path expression needs a parameter name');

  inherited Create(AName);
end;

function TPathExpression.GetExpression: string;
begin
  Result := PATH + FValue;
end;

end.
