// Nur die benutzten Funktionen aus MediaInfoDLL.h.
#include <stddef.h>
#include <wchar.h>

typedef enum MediaInfo_stream_C {
    MediaInfo_Stream_General,
    MediaInfo_Stream_Video,
    MediaInfo_Stream_Audio
} MediaInfo_stream_C;

typedef enum MediaInfo_info_C {
    MediaInfo_Info_Name,
    MediaInfo_Info_Text
} MediaInfo_info_C;

void *MediaInfo_New(void);
void MediaInfo_Delete(void *handle);
size_t MediaInfo_Open(void *handle, const wchar_t *file);
void MediaInfo_Close(void *handle);
const wchar_t *MediaInfo_Option(void *handle, const wchar_t *option, const wchar_t *value);
const wchar_t *MediaInfo_Get(void *handle, MediaInfo_stream_C kind, size_t number, const wchar_t *parameter,
                             MediaInfo_info_C info, MediaInfo_info_C search);
size_t MediaInfo_Count_Get(void *handle, MediaInfo_stream_C kind, size_t number);
