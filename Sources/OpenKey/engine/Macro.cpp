//
//  Macro.cpp
//  OpenKey
//
//  Created by Tuyen on 8/4/19.
//  Copyright © 2019 Tuyen Mai. All rights reserved.
//

#include "Macro.h"
#include "Vietnamese.h"
#include "Engine.h"
#include <iostream>
#include <memory.h>
#include <ctime>

using namespace std;

//main data
map<vector<Uint32>, MacroData> macroMap;

extern int vCodeTable;
//local variable
static int c = 0;
static bool _macroFlag = false;
static Uint16 _kChar = 0;
static Uint32 _charBuff;
static int _kMacro;

string (*macroClipboardText)() = nullptr;
bool (*macroValueResolver)(const string&, const string&, string&) = nullptr;

static const char* _weekdays[] = {"Chủ Nhật", "Thứ Hai", "Thứ Ba", "Thứ Tư", "Thứ Năm", "Thứ Sáu", "Thứ Bảy"};

#define MAX_MACRO_TEXT_SIZE 255 //the saved data keeps the text size in one byte
#define MAX_MACRO_CONTENT_SIZE 65535 //and the content size in two bytes
#define MAX_MACRO_COUNT 65535 //and the number of macros in two bytes

//positions of the content of the last macro found which come from a dynamic value: auto caps does not change them
static vector<bool> _valuePositions;

static bool hasDynamicValue(const string& content) {
    return content.find('{') != string::npos && content.find('}') != string::npos;
}

static bool knownValue(const string& name) {
    static const char* names[] = {"date", "time", "weekday", "day", "month", "year", "clipboard", "arg",
        "lunar", "amlich", "calc", "tien", "money", "number", "uuid", "unicode", "u", "symbol", "emoji"};
    for (const char* value : names) if (name == value) return true;
    return false;
}

struct MacroExpansionContext {
    struct tm now;
    const string* argument;
    const string* clipboard;
    bool readClipboard = false;
    string clipboardValue;
};

static bool dynamicValue(const string& name, const string& parameter, bool hasParameter,
                         MacroExpansionContext& context, string& value) {
    char buff[32];
    const struct tm& now = context.now;
    if (name == "arg" && !hasParameter) {
        if (context.argument == nullptr || context.argument->empty()) return false;
        value = *context.argument;
    } else if (name == "clipboard" && !hasParameter) {
        if (!context.readClipboard) {
            context.clipboardValue = context.clipboard ? *context.clipboard : macroClipboardText ? macroClipboardText() : "";
            context.readClipboard = true;
        }
        value = context.clipboardValue;
    } else if (name == "date" && !hasParameter) {
        snprintf(buff, sizeof(buff), "%02d/%02d/%04d", now.tm_mday, now.tm_mon + 1, now.tm_year + 1900);
        value = buff;
    } else if (name == "time" && !hasParameter) {
        snprintf(buff, sizeof(buff), "%02d:%02d", now.tm_hour, now.tm_min); value = buff;
    } else if (name == "weekday" && !hasParameter) {
        value = _weekdays[now.tm_wday];
    } else if (name == "day" && !hasParameter) {
        value = to_string(now.tm_mday);
    } else if (name == "month" && !hasParameter) {
        value = to_string(now.tm_mon + 1);
    } else if (name == "year" && !hasParameter) {
        value = to_string(now.tm_year + 1900);
    } else {
        return macroValueResolver != nullptr && macroValueResolver(name, parameter, value);
    }
    return true;
}

//Match braces once, then parse only the template syntax. A returned value is appended
//as plain data, so a clipboard/argument containing "{uuid}" cannot execute another token.
static bool expandRange(const string& content, const vector<size_t>& closing, size_t first, size_t last,
                        int depth, MacroExpansionContext& context, vector<pair<string, bool>>& parts) {
    if (depth > 8) return false;
    string text;
    size_t size = 0;
    for (size_t pos = first; pos < last;) {
        if (content[pos] != '{' || closing[pos] == string::npos || closing[pos] >= last) {
            text += content[pos++]; continue;
        }
        size_t nameEnd = pos+1;
        while (nameEnd < closing[pos] && nameEnd-pos <= 32 &&
               content[nameEnd] >= 'a' && content[nameEnd] <= 'z') nameEnd++;
        string name = content.substr(pos+1, nameEnd-pos-1);
        bool hasParameter = nameEnd < closing[pos] && content[nameEnd] == ':';
        if (!knownValue(name) || (nameEnd != closing[pos] && !hasParameter)) {
            text += content[pos++]; continue;
        }
        string parameter;
        if (hasParameter) {
            vector<pair<string, bool>> nested;
            if (!expandRange(content, closing, nameEnd+1, closing[pos], depth+1, context, nested)) return false;
            for (const auto& part : nested) parameter += part.first;
        }
        string value;
        if (!dynamicValue(name, parameter, hasParameter, context, value)) return false;
        size += text.size()+value.size();
        if (size > MAX_MACRO_CONTENT_SIZE) return false;
        if (!text.empty()) parts.emplace_back(text, false);
        text.clear(); parts.emplace_back(value, true);
        pos = closing[pos]+1;
    }
    if (size + text.size() > MAX_MACRO_CONTENT_SIZE) return false;
    if (!text.empty()) parts.emplace_back(text, false);
    return true;
}

static bool splitDynamicValues(const string& content, vector<pair<string, bool>>& parts,
                               const string* argument=nullptr, const string* clipboard=nullptr) {
    parts.clear();
    if (content.size() > MAX_MACRO_CONTENT_SIZE || (argument && argument->size() > 512)) return false;
    vector<size_t> closing(content.size(), string::npos), stack;
    for (size_t pos = 0; pos < content.size(); pos++) {
        if (content[pos] == '{') stack.push_back(pos);
        else if (content[pos] == '}' && !stack.empty()) {
            closing[stack.back()] = pos; stack.pop_back();
        }
    }
    time_t clock = std::time(nullptr);
    MacroExpansionContext context;
    localtime_r(&clock, &context.now);
    context.argument = argument; context.clipboard = clipboard;
    return expandRange(content, closing, 0, content.size(), 0, context, parts);
}

bool expandMacroContent(const string& content, string& output, const string* argument, const string* clipboard) {
    vector<pair<string, bool>> parts;
    if (!splitDynamicValues(content, parts, argument, clipboard)) { output.clear(); return false; }
    output.clear();
    for (const auto& part : parts) output += part.first;
    return true;
}

string fillMacroDynamicValues(const string& content) {
    string output;
    return expandMacroContent(content, output) ? output : content;
}

static void convert(const string& str, vector<Uint32>& outData) {
    outData.clear();
    wstring data = utf8ToWideString(str);
    Uint32 t = 0;
    int kSign = -1;
    int k = 0;
    for (int i = 0; i < data.size(); i++) {
        t = (Uint32)data[i];
        
        //find normal character fist
        if (_characterMap.find(t) != _characterMap.end()) {
            outData.push_back(_characterMap[t]);
            continue;
        }
        
        //find character which has tone/mark
        for (map<Uint32, vector<Uint16>>::iterator it = _codeTable[0].begin(); it != _codeTable[0].end(); ++it) {
            kSign = -1;
            k = 0;
            for (int j = 0; j < it->second.size(); j++) {
                if ((Uint16)t == it->second[j]) {
                    kSign = 0;
                    outData.push_back(_codeTable[vCodeTable][it->first][k] | CHAR_CODE_MASK);
                    break;
                }//end if
                k++;
            }
            if (kSign != -1)
                break;
        }
        if (kSign != -1)
            continue;
        
        //find other character
        outData.push_back(t | PURE_CHARACTER_MASK); //mark it as pure character
    }
}

/**
 * data structure:
 * byte 0 and 1: macro count
 *
 * byte n: macroText size (macroTextSize)
 * byte n + macroTextSize: macroText data
 *
 * byte m, m+1: macroContentSize
 * byte m+1 + macroContentSize: macroContent data
 *
 * ...
 * next macro
 */
void initMacroMap(const Byte* pData, const int& size) {
    macroMap.clear();
    if (pData == NULL || size < 2)
        return;
    Uint16 macroCount = 0;
    memcpy(&macroCount, pData, 2);
    size_t cursor = 2, total = (size_t)size;
    Uint8 macroTextSize;
    Uint16 macroContentSize;
    for (int i = 0; i < macroCount; i++) {
        //the saved data can be broken: never read after its end
        if (cursor + 1 > total)
            break;
        macroTextSize = pData[cursor++];
        if (cursor + macroTextSize + 2 > total)
            break;
        string macroText((char*)pData + cursor, macroTextSize);
        cursor += macroTextSize;
        
        memcpy(&macroContentSize, pData + cursor, 2);
        cursor+=2;
        if (cursor + macroContentSize > total)
            break;
        string macroContent((char*)pData + cursor, macroContentSize);
        cursor += macroContentSize;
        
        MacroData data;
        data.macroText = macroText;
        data.macroContent = macroContent;
        data.hasDynamicValue = hasDynamicValue(macroContent);
        
        vector<Uint32> key;
        convert(macroText, key);
        convert(macroContent, data.macroContentCode);
        
        macroMap[key] = data;
    }
}

void getMacroSaveData(vector<Byte>& outData) {
    //addMacro keeps the sizes in the limits of this format
    Uint16 totalMacro = (Uint16)min(macroMap.size(), (size_t)MAX_MACRO_COUNT);
    outData.push_back((Byte)totalMacro);
    outData.push_back((Byte)(totalMacro>>8));
    
    int saved = 0;
    for (std::map<vector<Uint32>, MacroData>::iterator it = macroMap.begin(); it != macroMap.end() && saved < totalMacro; ++it, ++saved) {
        outData.push_back((Byte)it->second.macroText.size());
        for (int j = 0; j < it->second.macroText.size(); j++) {
            outData.push_back(it->second.macroText[j]);
        }
        
        Uint16 macroContentSize = (Uint16)it->second.macroContent.size();
        outData.push_back((Byte)macroContentSize);
        outData.push_back(macroContentSize>>8);
        for (int j = 0; j < macroContentSize; j++) {
            outData.push_back(it->second.macroContent[j]);
        }
    }
}

static bool modifyCaseUnicode(Uint32& code, const bool& isUpperCase=true) {
    _charBuff = code;
    if (!(code & CHAR_CODE_MASK)) { //for normal char
        if (isUpperCase)
            code |= CAPS_MASK;
        else
            code &= ~CAPS_MASK;
        return code != _charBuff;
    }
    
    //for unicode character
    for (map<Uint32, vector<Uint16>>::iterator it = _codeTable[vCodeTable].begin(); it != _codeTable[vCodeTable].end(); ++it) {
        for (_kMacro = 0; _kMacro < it->second.size(); _kMacro++) {
            if ((Uint16)code == it->second[_kMacro]) {
                if (_kMacro % 2 == 0 && !isUpperCase)
                    _kMacro++;
                else if (_kMacro % 2 != 0 && isUpperCase)
                    _kMacro--;
                code = _codeTable[vCodeTable][it->first][_kMacro] | CHAR_CODE_MASK;
                return code != _charBuff;;
            }//end if
        }
    }
    return false;
}

//content to type: dynamic values are filled now
static bool getContentCode(const MacroData& data, vector<Uint32>& macroContentCode, const string* argument=nullptr) {
    _valuePositions.clear();
    if (!data.hasDynamicValue) {
        macroContentCode = data.macroContentCode;
        return true;
    }
    macroContentCode.clear();
    vector<pair<string, bool>> parts;
    if (!splitDynamicValues(data.macroContent, parts, argument)) return false;
    vector<Uint32> code;
    for (const pair<string, bool>& part : parts) {
        convert(part.first, code);
        macroContentCode.insert(macroContentCode.end(), code.begin(), code.end());
        _valuePositions.insert(_valuePositions.end(), code.size(), part.second);
    }
    return true;
}

static bool findMacroWithArgument(vector<Uint32>& key, vector<Uint32>& macroContentCode, const string* argument=nullptr, bool* found=nullptr) {
    for (c = 0; c < key.size(); c++) {
        key[c] = getCharacterCode(key[c]);
    }
    if (macroMap.find(key) != macroMap.end()) {
        if (argument && macroMap[key].macroContent.find("{arg}") == string::npos) return false;
        if (found) *found = true;
        return getContentCode(macroMap[key], macroContentCode, argument);
    }
    if (vAutoCapsMacro) {
        _macroFlag = false;
        if (key.size() > 1 && modifyCaseUnicode(key[1], false)) {
            _macroFlag = true;
            for (c = 2; c < key.size(); c++) {
                modifyCaseUnicode(key[c], false);
            }
        }
        
        if (key.size() > 0 && modifyCaseUnicode(key[0], false)) {
            if (macroMap.find(key) != macroMap.end()) {
                if (argument && macroMap[key].macroContent.find("{arg}") == string::npos) return false;
                if (found) *found = true;
                if (!getContentCode(macroMap[key], macroContentCode, argument)) return false;
                for (c = 0; c < macroContentCode.size(); c++) {
                    //a dynamic value (clipboard, date,...) is typed as it is
                    if (c < _valuePositions.size() && _valuePositions[c])
                        continue;
                    if (c == 0 || _macroFlag) {
                        _kChar = keyCodeToCharacter(macroContentCode[c]);
                        if (_kChar != 0) {
                            _kChar = toupper(_kChar);
                            macroContentCode[c] = _characterMap[_kChar];
                            continue;
                        }
                        if (macroContentCode[c] & CHAR_CODE_MASK) {
                            modifyCaseUnicode(macroContentCode[c]);
                        }
                    }
                }
                return true;
            }
        }
    }
    return false;
}

bool findMacro(vector<Uint32>& key, vector<Uint32>& macroContentCode) {
    return findMacroWithArgument(key, macroContentCode);
}

int resolveMacroInput(const string& text, vector<Uint32>& macroContentCode) {
    if (text.empty() || text.size() > 512) return 0;
    vector<Uint32> key;
    convert(text, key);
    bool found = false;
    if (findMacroWithArgument(key, macroContentCode, nullptr, &found)) return 1;
    if (found) return -1;
    //An exact alias containing ':' wins over an alias:argument invocation.
    size_t colon = text.rfind(':');
    while (colon != string::npos && colon > 0) {
        convert(text.substr(0, colon), key);
        string argument = text.substr(colon+1);
        found = false;
        if (findMacroWithArgument(key, macroContentCode, &argument, &found)) return 1;
        if (found) return -1;
        colon = text.rfind(':', colon-1);
    }
    return 0;
}

bool hasMacro(const string& macroName) {
    vector<Uint32> key;
    convert(macroName, key);
    return (macroMap.find(key) != macroMap.end());
}

void getAllMacro(vector<vector<Uint32>>& keys, vector<string>& macroTexts, vector<string>& macroContents) {
    keys.clear();
    macroTexts.clear();
    macroContents.clear();
    for (std::map<vector<Uint32>, MacroData>::iterator it = macroMap.begin(); it != macroMap.end(); ++it) {
        keys.push_back(it->first);
        macroTexts.push_back(it->second.macroText);
        macroContents.push_back(it->second.macroContent);
    }
}

bool addMacro(const string& macroText, const string& macroContent) {
    //the limits of the saved data
    if (macroText.empty() || macroText.size() > MAX_MACRO_TEXT_SIZE || macroContent.size() > MAX_MACRO_CONTENT_SIZE)
        return false;
    vector<Uint32> key;
    convert(macroText, key);
    if (macroMap.find(key) == macroMap.end()) { //add new macro
        if (macroMap.size() >= MAX_MACRO_COUNT)
            return false;
        MacroData data;
        data.macroText = macroText;
        data.macroContent = macroContent;
        data.hasDynamicValue = hasDynamicValue(macroContent);
        convert(macroContent, data.macroContentCode);
        macroMap[key] = data;
    } else { //edit this macro
        macroMap[key].macroContent = macroContent;
        macroMap[key].hasDynamicValue = hasDynamicValue(macroContent);
        convert(macroContent, macroMap[key].macroContentCode);
    }
    return true;
}

bool deleteMacro(const string& macroText) {
    vector<Uint32> key;
    convert(macroText, key);
    if (macroMap.find(key) != macroMap.end()) {
        macroMap.erase(key);
        return true;
    }
    return false;
}

void onTableCodeChange() {
    //the keys depend on the code table too, see findMacro
    map<vector<Uint32>, MacroData> rebuilt;
    for (std::map<vector<Uint32>, MacroData>::iterator it = macroMap.begin(); it != macroMap.end(); ++it) {
        MacroData data = it->second;
        vector<Uint32> key;
        convert(data.macroText, key);
        convert(data.macroContent, data.macroContentCode);
        rebuilt[key] = data;
    }
    macroMap.swap(rebuilt);
}

bool macrosUseClipboard() {
    for (std::map<vector<Uint32>, MacroData>::iterator it = macroMap.begin(); it != macroMap.end(); ++it) {
        if (it->second.hasDynamicValue && it->second.macroContent.find("{clipboard}") != string::npos)
            return true;
    }
    return false;
}
