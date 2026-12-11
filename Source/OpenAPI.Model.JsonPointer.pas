{******************************************************************************}
{                                                                              }
{  Delphi OpenAPI 3 Generator                                                  }
{  Copyright (c) 2018 Paolo Rossi                                              }
{  https://github.com/paolo-rossi/delphi-openapi                               }
{                                                                              }
{  Licensed under the MIT license                                              }
{                                                                              }
{******************************************************************************}
unit OpenAPI.Model.JsonPointer;

interface

uses
  System.SysUtils;

type
  /// <summary>
  ///   A JSON Pointer (RFC 6901) in its plain form, e.g. "/pets/0/name", as used in runtime expressions
  ///   ("$request.body#/url"). The URI fragment form of a "$ref" ("#/paths/~1pets%7Bid%7D") is percent-encoded
  ///   as well: decode it first (TOpenAPIResolver.NormalizeReference)
  /// </summary>
  TJSONPointer = class
  private
    FTokens: TArray<string>;
  public
    /// <summary>
    ///   Parses a pointer: "" is the whole document, otherwise it starts with "/". Raises EOpenAPIException if it
    ///   doesn't
    /// </summary>
    constructor Create(const APointer: string); overload;

    /// <summary>
    ///   A pointer to the reference tokens given (unescaped: "a/b" is one token)
    /// </summary>
    constructor Create(const ATokens: TArray<string>); overload;

    /// <summary>
    ///   Unescapes a reference token: "~1" is "/", "~0" is "~"
    /// </summary>
    class function Decode(const AToken: string): string; static;

    /// <summary>
    ///   Escapes a reference token: "~" is "~0", "/" is "~1"
    /// </summary>
    class function Encode(const AToken: string): string; static;

    /// <summary>
    ///   A new pointer to the parent, owned by the caller. Nil for the whole document
    /// </summary>
    function ParentPointer: TJSONPointer;

    /// <summary>
    ///   The pointer as text, tokens escaped: "" for the whole document
    /// </summary>
    function ToString: string; override;

    /// <summary>
    ///   The reference tokens, unescaped
    /// </summary>
    property Tokens: TArray<string> read FTokens;
  end;

implementation

uses
  OpenAPI.Core.Exceptions;

{ TJSONPointer }

constructor TJSONPointer.Create(const APointer: string);
var
  LParts: TArray<string>;
  LIndex: Integer;
begin
  inherited Create;
  if APointer.IsEmpty then
    Exit;

  if not APointer.StartsWith('/') then
    raise EOpenAPIException.CreateFmt('Invalid JSON Pointer "%s": it must be empty or start with "/"', [APointer]);

  // "/a/b" splits into "", "a", "b": the first part is before the first "/"
  LParts := APointer.Split(['/']);
  SetLength(FTokens, Length(LParts) - 1);
  for LIndex := 1 to High(LParts) do
    FTokens[LIndex - 1] := Decode(LParts[LIndex]);
end;

constructor TJSONPointer.Create(const ATokens: TArray<string>);
begin
  inherited Create;
  FTokens := Copy(ATokens);
end;

class function TJSONPointer.Decode(const AToken: string): string;
begin
  // "~1" first: "~01" is the token "~1", not "/"
  Result := AToken.Replace('~1', '/').Replace('~0', '~');
end;

class function TJSONPointer.Encode(const AToken: string): string;
begin
  // "~" first, so the "~" of "~1" isn't escaped again
  Result := AToken.Replace('~', '~0').Replace('/', '~1');
end;

function TJSONPointer.ParentPointer: TJSONPointer;
begin
  if Length(FTokens) = 0 then
    Exit(nil);

  Result := TJSONPointer.Create(Copy(FTokens, 0, Length(FTokens) - 1));
end;

function TJSONPointer.ToString: string;
var
  LToken: string;
begin
  Result := '';
  for LToken in FTokens do
    Result := Result + '/' + Encode(LToken);
end;

end.
