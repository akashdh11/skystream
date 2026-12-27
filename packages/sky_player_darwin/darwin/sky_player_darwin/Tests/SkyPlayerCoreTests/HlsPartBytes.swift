import Foundation

/// The beginnings of parts as ffmpeg 9 writes them, each a second of a test picture and of a tone.
///
///     ffmpeg -f lavfi -i testsrc2=size=320x180:rate=10:duration=1 -f lavfi -i sine=frequency=440:duration=1 \
///       -c:v libx265 -c:a aac -f hls -hls_time 1 hevc.m3u8
///
/// Of a transport stream they are the first three packets: its name, its programs, and the streams of its one program.
enum HlsPartBytes {
  static let hevc = bytes(
    """
    R0AREABC8CUAAcEAAP8B/wAB/IAUSBIBBkZGbXBlZwlTZXJ2aWNlMDF3fEPK//////////////////////////////////////////////////
    //////////////////////////////////////////////////////////////////////////////////////////////////////////////
    //////////////////////////////9HQAAQAACwDQABwQAAAAHwACqxBLL///////////////////////////////////////////////////
    //////////////////////////////////////////////////////////////////////////////////////////////////////////////
    /////////////////////////////////////////////////////////////0dQABAAArAdAAHBAADhAPAAJOEA8AYFBEhFVkMP4QHwAGw3z4
    r/////////////////////////////////////////////////////////////////////////////////////////////////////////////
    ////////////////////////////////////////////////////////////////////////////////////////////
    """)

  static let mpeg2 = bytes(
    """
    R0AREABC8CUAAcEAAP8B/wAB/IAUSBIBBkZGbXBlZwlTZXJ2aWNlMDF3fEPK//////////////////////////////////////////////////
    //////////////////////////////////////////////////////////////////////////////////////////////////////////////
    //////////////////////////////9HQAAQAACwDQABwQAAAAHwACqxBLL///////////////////////////////////////////////////
    //////////////////////////////////////////////////////////////////////////////////////////////////////////////
    /////////////////////////////////////////////////////////////0dQABAAArAXAAHBAADhAPAAAuEA8AAD4QHwAPZKA1X///////
    //////////////////////////////////////////////////////////////////////////////////////////////////////////////
    ////////////////////////////////////////////////////////////////////////////////////////////
    """)

  static let h264 = bytes(
    """
    R0AREABC8CUAAcEAAP8B/wAB/IAUSBIBBkZGbXBlZwlTZXJ2aWNlMDF3fEPK//////////////////////////////////////////////////
    //////////////////////////////////////////////////////////////////////////////////////////////////////////////
    //////////////////////////////9HQAAQAACwDQABwQAAAAHwACqxBLL///////////////////////////////////////////////////
    //////////////////////////////////////////////////////////////////////////////////////////////////////////////
    /////////////////////////////////////////////////////////////0dQABAAArAXAAHBAADhAPAAG+EA8AAP4QHwAC9EuZv///////
    //////////////////////////////////////////////////////////////////////////////////////////////////////////////
    ////////////////////////////////////////////////////////////////////////////////////////////
    """)

  /// AAC alone.
  static let sound = bytes(
    """
    R0AREABC8CUAAcEAAP8B/wAB/IAUSBIBBkZGbXBlZwlTZXJ2aWNlMDF3fEPK//////////////////////////////////////////////////
    //////////////////////////////////////////////////////////////////////////////////////////////////////////////
    //////////////////////////////9HQAAQAACwDQABwQAAAAHwACqxBLL///////////////////////////////////////////////////
    //////////////////////////////////////////////////////////////////////////////////////////////////////////////
    /////////////////////////////////////////////////////////////0dQABAAArASAAHBAADhAPAAD+EA8AC2m8DZ//////////////
    //////////////////////////////////////////////////////////////////////////////////////////////////////////////
    ////////////////////////////////////////////////////////////////////////////////////////////
    """)

  /// MPEG sound alone, as a radio of a TV network.
  static let mp2 = bytes(
    """
    R0AREABC8CUAAcEAAP8B/wAB/IAUSBIBBkZGbXBlZwlTZXJ2aWNlMDF3fEPK//////////////////////////////////////////////////
    //////////////////////////////////////////////////////////////////////////////////////////////////////////////
    //////////////////////////////9HQAAQAACwDQABwQAAAAHwACqxBLL///////////////////////////////////////////////////
    //////////////////////////////////////////////////////////////////////////////////////////////////////////////
    /////////////////////////////////////////////////////////////0dQABAAArASAAHBAADhAPAAA+EA8ADXhkRc//////////////
    //////////////////////////////////////////////////////////////////////////////////////////////////////////////
    ////////////////////////////////////////////////////////////////////////////////////////////
    """)

  /// MPEG-2 behind forty sounds: the list of its streams takes more than two packets.
  static let fortySounds = bytes(
    """
    R0AREABC8CUAAcEAAP8B/wAB/IAUSBIBBkZGbXBlZwlTZXJ2aWNlMDF3fEPK//////////////////////////////////////////////////
    //////////////////////////////////////////////////////////////////////////////////////////////////////////////
    //////////////////////////////9HQAAQAACwDQABwQAAAAHwACqxBLL///////////////////////////////////////////////////
    //////////////////////////////////////////////////////////////////////////////////////////////////////////////
    /////////////////////////////////////////////////////////////0dQABAAArHKAAHBAADhKPAAA+EA8AYKBGVuZwAD4QHwBgoEZW
    5nAAPhAvAGCgRlbmcAA+ED8AYKBGVuZwAD4QTwBgoEZW5nAAPhBfAGCgRlbmcAA+EG8AYKBGVuZwAD4QfwBgoEZW5nAAPhCPAGCgRlbmcAA+EJ
    8AYKBGVuZwAD4QrwBgoEZW5nAAPhC/AGCgRlbmcAA+EM8AYKBGVuZwAD4Q3wBgoEZW5nAAPhDvAGCgRlbmcAA+EP8AYKRxAAEQRlbmcAA+EQ8A
    YKBGVuZwAD4RHwBgoEZW5nAAPhEvAGCgRlbmcAA+ET8AYKBGVuZwAD4RTwBgoEZW5nAAPhFfAGCgRlbmcAA+EW8AYKBGVuZwAD4RfwBgoEZW5n
    AAPhGPAGCgRlbmcAA+EZ8AYKBGVuZwAD4RrwBgoEZW5nAAPhG/AGCgRlbmcAA+Ec8AYKBGVuZwAD4R3wBgoEZW5nAAPhHvAGCgRlbmcAA+Ef8A
    YKBGVuZwAD4SBHEAAS8AYKBGVuZwAD4SHwBgoEZW5nAAPhIvAGCgRlbmcAA+Ej8AYKBGVuZwAD4STwBgoEZW5nAAPhJfAGCgRlbmcAA+Em8AYK
    BGVuZwAD4SfwBgoEZW5nAALhKPAAjzXbmf////////////////////////////////////////////////////////////////////////////
    ///////////////////////////////////////////w==
    """)

  /// H.264 under AES-128.
  static let locked = bytes(
    """
    wAOn8xatTm0llhR/8+feSJrJiL3ZCAtJZvLfK9bWv3iFDHru95JMglYtCvfokdVhKGlgyyGMwn8/igL0cNeyM9yxQY9naDJLHmTohztfA4pSi3
    9KgBdqIi/QnPwLcCfzFv80QWk4rWYFKr91bvl4Dv2csU9ybjp/w1ZGgm6fCmG2yPst1WPZsIsGI2Os/3eL9u7VllXqn23mBluLbo/1V4iRD+uN
    vZhhx9MYPNtsnAeGhn7MnRMgRW07ttd6VwBtbnIFAIVRtTcVxS6axQZGVueR+BGLdwpzOEZY2OFbVdT/C/sLv78YQ3V4mly6KUuIv7pU897jVE
    2qWURmoGV5qM2LWvbIb/isgBHL5n6gxHJd6w7aP5vWZlBaDunS+M8z/vgjVRgh6OjQXGDJnOCEEnHC+lI0dVJtoSD//YhfvK1etFlUHNJyojCW
    vemFqw5cAKY1A2oTAHFgmErGOQeiEbPXgIp82q6uZTX8iK3pqprcCnmKRVI7ER/eznNuV+duqCEuMV3m7IRPB8MTwAO0f7ZE3nKXbxsuxVPyUp
    VhS/FsOU7xdRwao83eTeyKELoUjyQhUi1v4nnY2f6v+CmDmGoVD+Zm2gPl/Ak7JCVu7DZYQp97qzPpDE6LWYu7foaJF3PeYLXlx3AlGYTI/Pv1
    /paZgXq44RXQVA3pcPtT8Qd2MXEmPaOxl8tFjBSxbqtvcpyZgBh67T/6HStEXkJxtdVvzm2D5cqDO+QnQYgrJn4z/aIm
    """)

  /// What `EXT-X-MAP` names: AV1 and AAC.
  static let av1Header = bytes(
    """
    AAAAIGZ0eXBpc281AAACAGlzbzVpc282YXYwMW1wNDEAAAUPbW9vdgAAAGxtdmhkAAAAAAAAAAAAAAAAAACsRAAAAAAAAQAAAQAAAAAAAAAAAA
    AAAAEAAAAAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAgAAAg50cmFrAAAAXHRraGQA
    AAADAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAABAAAAAAUAAAAC0AA
    AAAAAwZWR0cwAAAChlbHN0AAAAAAAAAAIAAAQA/////wABAAAAAAAAAAAAAAABAAAAAAF6bWRpYQAAACBtZGhkAAAAAAAAAAAAAAAAAAAoAAAA
    AABVxAAAAAAALWhkbHIAAAAAAAAAAHZpZGUAAAAAAAAAAAAAAABWaWRlb0hhbmRsZXIAAAABJW1pbmYAAAAUdm1oZAAAAAEAAAAAAAAAAAAAAC
    RkaW5mAAAAHGRyZWYAAAAAAAAAAQAAAAx1cmwgAAAAAQAAAOVzdGJsAAAAmXN0c2QAAAAAAAAAAQAAAIlhdjAxAAAAAAAAAAEAAAAAAAAAAAAA
    AAAAAAAAAUAAtABIAAAASAAAAAAAAAABF0xhdmM2My4yNC4xMDAgbGlic3Z0YXYxAAAAAAAAAAAAGP//AAAAGWF2MUOBAAwACgsCAAAFYef2YB
    fAAgAAAApmaWVsAQAAAAAQcGFzcAAAAAEAAAABAAAAEHN0dHMAAAAAAAAAAAAAABBzdHNjAAAAAAAAAAAAAAAUc3RzegAAAAAAAAAAAAAAAAAA
    ABBzdGNvAAAAAAAAAAAAAAHjdHJhawAAAFx0a2hkAAAAAwAAAAAAAAAAAAAAAgAAAAAAAAAAAAAAAAAAAAAAAAABAQAAAAABAAAAAAAAAAAAAA
    AAAAAAAQAAAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAAAAAAAJGVkdHMAAAAcZWxzdAAAAAAAAAABAAAAAAAAAAAAAQAAAAABW21kaWEAAAAgbWRo
    ZAAAAAAAAAAAAAAAAAAArEQAAAAAVcQAAAAAAC1oZGxyAAAAAAAAAABzb3VuAAAAAAAAAAAAAAAAU291bmRIYW5kbGVyAAAAAQZtaW5mAAAAEH
    NtaGQAAAAAAAAAAAAAACRkaW5mAAAAHGRyZWYAAAAAAAAAAQAAAAx1cmwgAAAAAQAAAMpzdGJsAAAAfnN0c2QAAAAAAAAAAQAAAG5tcDRhAAAA
    AAAAAAEAAAAAAAAAAAABABAAAAAArEQAAAAAADZlc2RzAAAAAAOAgIAlAAIABICAgBdAFQAAAAABDYgAAQ2IBYCAgAUSCFblAAaAgIABAgAAAB
    RidHJ0AAAAAAABDYgAAQ2IAAAAEHN0dHMAAAAAAAAAAAAAABBzdHNjAAAAAAAAAAAAAAAUc3RzegAAAAAAAAAAAAAAAAAAABBzdGNvAAAAAAAA
    AAAAAABIbXZleAAAACB0cmV4AAAAAAAAAAEAAAABAAAAAAAAAAAAAAAAAAAAIHRyZXgAAAAAAAAAAgAAAAEAAAAAAAAAAAAAAAAAAABidWR0YQ
    AAAFptZXRhAAAAAAAAACFoZGxyAAAAAAAAAABtZGlyYXBwbAAAAAAAAAAAAAAAAC1pbHN0AAAAJal0b28AAAAdZGF0YQAAAAEAAAAATGF2ZjYz
    LjE2LjEwMA==
    """)

  /// The same for AAC alone.
  static let soundHeader = bytes(
    """
    AAAAHGZ0eXBpc281AAACAGlzbzVpc282bXA0MQAAAuFtb292AAAAbG12aGQAAAAAAAAAAAAAAAAAAKxEAAAAAAABAAABAAAAAAAAAAAAAAAAAQ
    AAAAAAAAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAACAAAB43RyYWsAAABcdGtoZAAAAAMA
    AAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAAAAAAAAAQEAAAAAAQAAAAAAAAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAAC
    RlZHRzAAAAHGVsc3QAAAAAAAAAAQAAAAAAAAAAAAEAAAAAAVttZGlhAAAAIG1kaGQAAAAAAAAAAAAAAAAAAKxEAAAAAFXEAAAAAAAtaGRscgAA
    AAAAAAAAc291bgAAAAAAAAAAAAAAAFNvdW5kSGFuZGxlcgAAAAEGbWluZgAAABBzbWhkAAAAAAAAAAAAAAAkZGluZgAAABxkcmVmAAAAAAAAAA
    EAAAAMdXJsIAAAAAEAAADKc3RibAAAAH5zdHNkAAAAAAAAAAEAAABubXA0YQAAAAAAAAABAAAAAAAAAAAAAQAQAAAAAKxEAAAAAAA2ZXNkcwAA
    AAADgICAJQABAASAgIAXQBUAAAAAAQ2IAAENiAWAgIAFEghW5QAGgICAAQIAAAAUYnRydAAAAAAAAQ2IAAENiAAAABBzdHRzAAAAAAAAAAAAAA
    AQc3RzYwAAAAAAAAAAAAAAFHN0c3oAAAAAAAAAAAAAAAAAAAAQc3RjbwAAAAAAAAAAAAAAKG12ZXgAAAAgdHJleAAAAAAAAAABAAAAAQAAAAAA
    AAAAAAAAAAAAAGJ1ZHRhAAAAWm1ldGEAAAAAAAAAIWhkbHIAAAAAAAAAAG1kaXJhcHBsAAAAAAAAAAAAAAAALWlsc3QAAAAlqXRvbwAAAB1kYX
    RhAAAAAQAAAABMYXZmNjMuMTYuMTAw
    """)

  private static func bytes(_ text: String) -> Data { Data(base64Encoded: text, options: .ignoreUnknownCharacters)! }
}
