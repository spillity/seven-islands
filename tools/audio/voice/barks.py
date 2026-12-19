"""NPC bark lines: short street reactions, hawker calls and cop lines.

Each bark is (text, level). level 0 = clean, 1 = mild (साला, अबे), 2 = full
street swearing. The game's language filter (Clean / Mild / Full) plays only
barks at or below the chosen level; subtitles show the same Devanagari text.
Voice groups say who speaks a category: the generator renders every line in
every voice of the group, so a crowd doesn't repeat one timbre.
Original lines by the project, CC BY-SA 4.0.
"""

GROUPS = {
    "street": ["street_m1", "street_m2", "street_m3", "street_f1", "street_f2"],
    "male": ["street_m1", "street_m2", "street_m3"],
    "driver": ["driver_m1", "driver_m2"],
    "cop": ["cop_m1"],
    "hawker": ["hawker_m1", "hawker_m2"],
    "auntie": ["auntie_f1"],
}

# category: (group, [(text, level), ...])
BARKS = {
    # a vehicle comes close or brushes past a pedestrian
    "near_miss": ("street", [
        ("अरे! देख के चला ना!", 0),
        ("अरे बाप रे!", 0),
        ("भाई, साइड से!", 0),
        ("आँखें हैं कि बटन?", 0),
        ("अरे बाबा, हळू!", 0),
        ("अबे ओ, अंधा है क्या?", 1),
        ("साला, मारेगा क्या?", 1),
        ("अबे, तेरे बाप का रस्ता है क्या?", 1),
        ("आयला, डोकं फिरलंय का?", 1),
        ("चूतिया है क्या बे?", 2),
        ("भेनचोद, देख के चला!", 2),
        ("भोसडीके, धीरे चला!", 2),
    ]),
    # a pedestrian gets knocked down
    "hit": ("street", [
        ("आह! मेरा पैर!", 0),
        ("अरे मार डाला!", 0),
        ("कोई पकड़ो इसको!", 0),
        ("आई गं!", 0),
        ("साला, गिरा दिया!", 1),
        ("अबे रुक, भाग कहाँ रहा है?", 1),
        ("मादरचोद, रुक तू!", 2),
        ("भेनचोद, पैसे दे अब!", 2),
    ]),
    # Adi walks into someone
    "bump": ("street", [
        ("सॉरी बोल ना कम से कम।", 0),
        ("ओ भाई, धक्का मत दे।", 0),
        ("Excuse me, hello?", 0),
        ("अरे, जगह नहीं दिख रही?", 0),
        ("क्या रे, चढ़ेगा क्या ऊपर?", 1),
        ("अबे हट!", 1),
        ("चल निकल, चूतिये।", 2),
    ]),
    # another driver after a crash or when cut off
    "road_rage": ("driver", [
        ("अरे भाई, इंडिकेटर नाम की चीज़ होती है!", 0),
        ("लाइसेंस किसने दिया तेरे को?", 0),
        ("गाड़ी है या खिलौना?", 0),
        ("साला, नया नया चलाना सीखा है क्या?", 1),
        ("अबे, गाड़ी साइड में ले!", 1),
        ("बाप का रोड है क्या, साले?", 1),
        ("भेनचोद, ठोक दिया ना!", 2),
        ("भोसडीके, पैसे कौन देगा अब?", 2),
        ("मादरचोद, रुक, बताता हूँ!", 2),
    ]),
    # Adi honks at a driver or a pedestrian
    "honked_at": ("street", [
        ("हाँ हाँ, जा रहा हूँ!", 0),
        ("हॉर्न मत बजा, सुनाई देता है!", 0),
        ("इतनी जल्दी है तो उड़ के जा।", 0),
        ("अबे, सब्र कर!", 1),
        ("बजा ले, साला।", 1),
        ("हॉर्न अपने गांड में डाल।", 2),
    ]),
    # Adi steals a car
    "carjacked": ("driver", [
        ("अरे! मेरी गाड़ी!", 0),
        ("चोर! चोर! पकड़ो!", 0),
        ("पुलिस! पुलिस!", 0),
        ("साला, गाड़ी लेके भागा!", 1),
        ("भेनचोद, मेरी EMI बाकी है!", 2),
    ]),
    # police
    "cop_warn": ("cop", [
        ("ए, गाड़ी साइड में लगा।", 0),
        ("लाइसेंस दिखा।", 0),
        ("हेल्मेट कहाँ है तेरा?", 0),
        ("ज़्यादा हीरो मत बन।", 0),
    ]),
    "cop_chase": ("cop", [
        ("रुक! रुक जा!", 0),
        ("गाड़ी रोक, अभी के अभी!", 0),
        ("कंट्रोल, एक लड़का भाग रहा है, स्कूटर पे!", 0),
        ("साला, भागेगा कहाँ?", 1),
        ("अबे रुक, वरना डंडा पड़ेगा!", 1),
        ("रुक भोसडीके!", 2),
    ]),
    "cop_bribe": ("cop", [
        ("चलो, चाय-पानी हो जाए।", 0),
        ("ठीक है, आज के लिए जा।", 0),
        ("अगली बार सीधा थाने।", 0),
    ]),
    # hawkers call out near stalls
    "hawker": ("hawker", [
        ("चाय! गरम चाय!", 0),
        ("वडा पाव! गरमा गरम वडा पाव!", 0),
        ("भुट्टा! भुट्टा ले लो!", 0),
        ("नींबू पानी, ठंडा ठंडा!", 0),
        ("दस का दो, दस का दो!", 0),
        ("कांदा भजी, ताज़ा ताज़ा!", 0),
        ("पेपर! आज का पेपर!", 0),
        ("छत्री, छत्री! बारिश आ रही है!", 0),
    ]),
    # aunties and elders comment as Adi passes
    "auntie": ("auntie", [
        ("आजकल के लड़के, बाप रे।", 0),
        ("हेल्मेट पहन, बेटा!", 0),
        ("इतनी तेज़? घर पे माँ है ना?", 0),
        ("अरे, ये मोरे का लड़का है ना?", 0),
    ]),
    # friendly greetings when Adi talks to a random NPC
    "greet": ("street", [
        ("क्या रे, कैसा है?", 0),
        ("बोल भाई।", 0),
        ("नमस्ते।", 0),
        ("काय रे, कसा आहेस?", 0),
        ("Hello hello!", 0),
        ("हाँ बोलो, क्या चाहिए?", 0),
    ]),
    # crowd panics when the police chase or a crash happens nearby
    "panic": ("street", [
        ("भागो!", 0),
        ("अरे, बचाओ!", 0),
        ("पुलिस आई, पुलिस!", 0),
        ("आयला, बघ बघ!", 0),
    ]),
    # crowd cheers (dhol, festival, a good stunt)
    "cheer": ("street", [
        ("वाह!", 0),
        ("एक नंबर!", 0),
        ("क्या बात है!", 0),
        ("गणपती बाप्पा मोरया!", 0),
        ("जोरात!", 0),
    ]),
    # Meter Down passengers
    "passenger": ("street", [
        ("भैया, जल्दी चलो, लेट हो रहा है।", 0),
        ("भैया, लेफ्ट से लेना।", 0),
        ("मीटर से ही चलना, हाँ?", 0),
        ("आराम से भाई, जान प्यारी है।", 0),
        ("बढ़िया चलाया, ये रख लो।", 0),
    ]),
}
