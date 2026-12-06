/*
	SubtitleTranslate - Ollama
	Local LLM subtitle translation for PotPlayer.

	Pipeline: PotPlayer built-in Whisper ASR (installed under PotPlayer's own
	Module\Whisper directory) produces the source subtitle line, then this plugin
	sends it to a local Ollama server and returns the translated text.

	Login dialog:
		User field     -> server base URL, default http://127.0.0.1:11434
		Password field -> model name, default qwen2.5:7b
	Leaving both empty uses the defaults above.

	Notes:
	- Keep the model warm (keep_alive) - a cold load takes ~10s, far too slow for subtitles.
	- Prefer a NON-thinking model. qwen3:* always emits reasoning text and will burn
	  the whole token budget before the translation, so it is unusable here.
	- Compile errors are printed to PotPlayer's AngelScript console window.
*/

// ---------------------------------------------------------------- config

string g_BaseUrl    = "http://127.0.0.1:11434";
string g_Model      = "qwen2.5:7b";
int    g_NumCtx     = 2048;
int    g_NumPredict = 120;
bool   g_Context    = true;          // feed previous lines back for coherence

const int MAX_RECENT = 3;
const int MAX_CTX_CHARS = 300;

array<string> g_Recent;              // rolling "src -> dst" pairs
string g_UA = "PotPlayer-SubtitleTranslate-Ollama/1.0";

// ---------------------------------------------------------------- helpers

string JsonEsc(const string &in s)
{
	string acc;

	for (uint i = 0; i < s.length(); i++)
	{
		if (s[i] == 34)			acc += "\\\"";
		else if (s[i] == 92)	acc += "\\\\";
		else if (s[i] == 10)	acc += "\\n";
		else if (s[i] == 13)	acc += "";
		else if (s[i] == 9)		acc += " ";
		else					acc += s.substr(i, 1);
	}

	return acc;
}

string Collapse(const string &in s)
{
	string acc;
	bool lastSpace = true;

	uint b = 0;
	uint e = s.length();

	while (b < e)
	{
		if (s[b] == 32 || s[b] == 9 || s[b] == 10 || s[b] == 13) b++;
		else break;
	}
	while (e > b)
	{
		if (s[e - 1] == 32 || s[e - 1] == 9 || s[e - 1] == 10 || s[e - 1] == 13) e--;
		else break;
	}

	for (uint i = b; i < e; i++)
	{
		if (s[i] == 32 || s[i] == 9 || s[i] == 10 || s[i] == 13)
		{
			if (!lastSpace) { acc += " "; lastSpace = true; }
		}
		else
		{
			acc += s.substr(i, 1);
			lastSpace = false;
		}
	}

	if (acc.length() >= 2 && acc[0] == 34 && acc[acc.length() - 1] == 34)
		acc = acc.substr(1, acc.length() - 2);

	return acc;
}

string ExtractField(string json)
{
	JsonReader Reader;
	JsonValue Root;
	string ret = "";

	if (Reader.parse(json, Root) && Root.isObject())
	{
		JsonValue r = Root["response"];
		if (r.isString())
		{
			ret = r.asString();
		}
		else
		{
			JsonValue e = Root["error"];
			if (e.isString()) ret = e.asString();
		}
	}

	return ret;
}

string LangName(const string &in code)
{
	if (code == "auto") return "the original spoken language (detect it yourself)";
	return code;
}

void PushRecent(const string &in src, const string &in text, const string &in dst, const string &in outTxt)
{
	string t = text;
	string o = outTxt;

	if (t.length() > MAX_CTX_CHARS) t = t.substr(0, MAX_CTX_CHARS);
	if (o.length() > MAX_CTX_CHARS) o = o.substr(0, MAX_CTX_CHARS);

	g_Recent.insertLast("  " + src + ": " + t + "  =>  " + dst + ": " + o);
	while (int(g_Recent.length()) > MAX_RECENT) g_Recent.removeAt(0);
}

// ---------------------------------------------------------------- plugin API

void OnInitialize() {}
void OnFinalize()   {}

string GetTitle()
{
	return "{$CP949=Ollama 로컬 번역$}{$CP950=Ollama 本地翻譯$}{$CP0=Ollama Local LLM}";
}

string GetVersion() { return "1.0"; }

string GetDesc()
{
	return "Translate subtitles with a local LLM via Ollama. Default http://127.0.0.1:11434 + qwen2.5:7b";
}

string GetLoginTitle()
{
	return "Local LLM via Ollama";
}

string GetLoginDesc()
{
	return "User = server base URL, Password = model name. Leave empty for http://127.0.0.1:11434 + qwen2.5:7b";
}

string GetUserText()     { return "Server URL:"; }
string GetPasswordText() { return "Model:"; }

string ServerLogin(string User, string Pass)
{
	string a = User;
	string p = Pass;

	if (a.length() > 0 && a.find("http") == 0)
	{
		g_BaseUrl = a;
		if (p.length() > 0) g_Model = p;
	}
	else if (a.length() > 0)
	{
		g_Model = a;
		if (p.length() > 0 && p.find("http") == 0) g_BaseUrl = p;
	}
	else if (p.length() > 0)
	{
		g_Model = p;
	}

	// strip a trailing slash so the url joins cleanly
	while (g_BaseUrl.length() > 0 && g_BaseUrl[g_BaseUrl.length() - 1] == 47)
		g_BaseUrl = g_BaseUrl.substr(0, g_BaseUrl.length() - 1);

	g_Recent.removeRange(0, g_Recent.length());
	return "200 ok";
}

void ServerLogout()
{
	g_Recent.removeRange(0, g_Recent.length());
}

array<string> GetSrcLangs()
{
	array<string> ret = {
		"auto",
		"Japanese",
		"English",
		"Korean",
		"Simplified Chinese",
		"Traditional Chinese",
		"Russian",
		"French",
		"German",
		"Spanish",
		"Thai",
		"Vietnamese"
	};
	return ret;
}

array<string> GetDstLangs()
{
	array<string> ret = {
		"Simplified Chinese",
		"Traditional Chinese",
		"English",
		"Japanese",
		"Korean"
	};
	return ret;
}

string Translate(string Text, string &in SrcLang, string &in DstLang)
{
//	HostOpenConsole();	// uncomment while debugging

	if (Text.length() == 0) return "";

	string src = LangName(SrcLang);
	string dst = DstLang;
	if (dst.length() == 0) dst = "Simplified Chinese";

	string prompt;
	prompt += "You are a professional film/TV subtitle translator.\n";
	prompt += "Translate one subtitle line from " + src + " into " + dst + ".\n";
	prompt += "Rules:\n";
	prompt += "- Output ONLY the translation. No quotes, pinyin, romaji, notes, no explanation.\n";
	prompt += "- Keep it short and natural, the way real subtitles read.\n";
	prompt += "- Keep character names and honorifics consistent with the previous lines.\n";

	if (g_Context && g_Recent.length() > 0)
	{
		prompt += "Previous lines (for context only, do NOT translate them):\n";
		for (uint i = 0; i < g_Recent.length(); i++)
			prompt += g_Recent[i] + "\n";
	}

	prompt += "Subtitle line: " + Text + "\n";
	prompt += "Translation:";

	string body = "{\"model\":\"" + JsonEsc(g_Model) + "\"";
	body += ",\"prompt\":\"" + JsonEsc(prompt) + "\"";
	body += ",\"stream\":false";
	body += ",\"think\":false";
	body += ",\"keep_alive\":\"30m\"";
	body += ",\"options\":{\"temperature\":0.2,\"top_p\":0.9";
	body += ",\"num_predict\":" + formatInt(g_NumPredict);
	body += ",\"num_ctx\":" + formatInt(g_NumCtx) + "}}";

	HostIncTimeOut(30000);

	string header = "Content-Type: application/json\r\nAccept: application/json\r\n";
	string raw = HostUrlGetString(g_BaseUrl + "/api/generate", g_UA, header, body);

	string res = Collapse(ExtractField(raw));

	if (res.length() > 0)
	{
		if (g_Context)
		{
			string sTag = SrcLang;
			if (sTag.length() == 0) sTag = "auto";
			PushRecent(sTag, Text, dst, res);
		}

		SrcLang = "UTF8";
		DstLang = "UTF8";
		return res;
	}

	return "";
}
