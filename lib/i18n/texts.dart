import 'package:flutter/foundation.dart';

/// Every text of the app: English, Marathi, Hindi. `{x}` is filled in. Dates, numbers and names stay as they are.
const Map<String, List<String>> texts = {
  'appName': ['Smart Maitrin', 'स्मार्ट मैत्रीण', 'स्मार्ट मैत्रिन'],
  'testApp': ['Test app. Not for real deliveries.', 'चाचणी ॲप. खऱ्या वितरणासाठी नाही.', 'टेस्ट ऐप. असली वितरण के लिए नहीं.'],
  // signing in
  'signInHelp': ['Sign in with your mobile number and PIN', 'मोबाइल नंबर आणि पिन टाकून प्रवेश करा', 'मोबाइल नंबर और पिन डालकर प्रवेश करें'],
  'mobile': ['Mobile number', 'मोबाइल नंबर', 'मोबाइल नंबर'],
  'pin': ['6-digit PIN', '६ अंकी पिन', '6 अंकों का पिन'],
  'signIn': ['Sign in', 'प्रवेश करा', 'प्रवेश करें'],
  'mobileWrong': ['Enter your 10-digit mobile number', '१० अंकी मोबाइल नंबर टाका', '10 अंकों का मोबाइल नंबर डालें'],
  'pinWrong': ['Enter the 6 digits of your PIN', 'पिनचे ६ अंक टाका', 'पिन के 6 अंक डालें'],
  'signInWrong': ['Wrong mobile number or PIN', 'मोबाइल नंबर किंवा पिन चुकीचा आहे', 'मोबाइल नंबर या पिन ग़लत है'],
  'tooMany': ['Too many wrong tries. Try again in 15 minutes.', 'खूप वेळा चुकले. १५ मिनिटांनी पुन्हा प्रयत्न करा.', 'बहुत बार ग़लत हुआ. 15 मिनट बाद फिर कोशिश करें.'],
  'otherPhone': ['Your account is used on another phone. Ask your Manager to release that phone.', 'तुमचे खाते दुसऱ्या फोनवर वापरात आहे. तो फोन मोकळा करण्यास मॅनेजरला सांगा.', 'आपका खाता दूसरे फ़ोन पर चल रहा है. मैनेजर से वह फ़ोन हटाने को कहें.'],
  'notForRole': ['This app is for drivers, Maitrins and cleaners. Use the web page for your work.', 'हे ॲप चालक, मैत्रीण आणि स्वच्छता कर्मचारी यांच्यासाठी आहे. तुमच्या कामासाठी वेब पेज वापरा.', 'यह ऐप ड्राइवर, मैत्रिन और सफ़ाई कर्मचारी के लिए है. अपने काम के लिए वेब पेज का उपयोग करें.'],
  'noNetworkSignIn': ['No network. Signing in needs the network.', 'नेटवर्क नाही. प्रवेशासाठी नेटवर्क लागते.', 'नेटवर्क नहीं है. प्रवेश के लिए नेटवर्क चाहिए.'],
  'signInAgain': ['Please sign in again. Your saved entries are kept and will be sent.', 'पुन्हा प्रवेश करा. तुमच्या जतन केलेल्या नोंदी सुरक्षित आहेत आणि पाठवल्या जातील.', 'फिर से प्रवेश करें. आपकी सहेजी हुई प्रविष्टियाँ सुरक्षित हैं और भेजी जाएँगी.'],
  'signOut': ['Sign out', 'बाहेर पडा', 'बाहर निकलें'],
  'signOutWait': ['Some entries are not finished. Send or remove them first.', 'काही नोंदी अपूर्ण आहेत. आधी त्या पाठवा किंवा काढून टाका.', 'कुछ प्रविष्टियाँ बाक़ी हैं. पहले उन्हें भेजें या हटाएँ.'],
  'language': ['Language', 'भाषा', 'भाषा'],
  // trips
  'myTrips': ['My trips', 'माझ्या फेऱ्या', 'मेरी फेरियाँ'],
  'today': ['Today', 'आज', 'आज'],
  'late': ['Late', 'उशीर झाला', 'देरी हुई'],
  'next': ['Next', 'पुढील', 'अगली'],
  'noTrips': ['You have no trip today.', 'आज तुमची फेरी नाही.', 'आज आपकी कोई फेरी नहीं है.'],
  'noTripsYet': ['Connect to the network once to load your trips.', 'फेऱ्या पाहण्यासाठी एकदा नेटवर्क चालू करा.', 'फेरियाँ देखने के लिए एक बार नेटवर्क चालू करें.'],
  'updated': ['Updated {x}', '{x} ला अद्ययावत', '{x} को अपडेट'],
  'update': ['Update', 'अद्ययावत करा', 'अपडेट करें'],
  'schoolsDone': ['{x} of {y} schools done', '{y} पैकी {x} शाळा पूर्ण', '{y} में से {x} स्कूल पूरे'],
  'vehicle': ['Vehicle', 'गाडी', 'गाड़ी'],
  'noVehicle': ['No vehicle yet', 'गाडी अजून ठरली नाही', 'गाड़ी अभी तय नहीं'],
  'driver': ['Driver', 'चालक', 'ड्राइवर'],
  'maitrin': ['Maitrin', 'मैत्रीण', 'मैत्रिन'],
  'hub': ['Hub', 'हब', 'हब'],
  'pads': ['{x} pads', '{x} पॅड', '{x} पैड'],
  'packets': ['{x} packets', '{x} पाकिटे', '{x} पैकेट'],
  'notLoaded': ['The hub has not loaded the pads yet. Update when the vehicle is loaded, before you leave.', 'हबने अजून गाडीत पॅड भरलेले नाहीत. गाडी भरल्यावर, निघण्यापूर्वी अद्ययावत करा.', 'हब ने अभी गाड़ी में पैड नहीं भरे हैं. गाड़ी भरने के बाद, निकलने से पहले अपडेट करें.'],
  'startTrip': ['Start trip', 'फेरी सुरू करा', 'फेरी शुरू करें'],
  'startFirst': ['Start the trip first.', 'आधी फेरी सुरू करा.', 'पहले फेरी शुरू करें.'],
  'started': ['Trip started', 'फेरी सुरू झाली', 'फेरी शुरू हुई'],
  'allDone': ['All schools are done. Go back to the hub and hand over what is left.', 'सर्व शाळा पूर्ण. हबवर परत जा आणि शिल्लक पॅड जमा करा.', 'सभी स्कूल पूरे. हब पर लौटें और बचे हुए पैड जमा करें.'],
  // school
  'waiting': ['To do', 'बाकी', 'बाक़ी'],
  'delivered': ['Delivered', 'दिले', 'दिया गया'],
  'notServed': ['Not served', 'दिले नाही', 'नहीं दिया'],
  'skipped': ['Nothing to give', 'देण्याचे काही नाही', 'कुछ देना नहीं'],
  'unsentTag': ['Not sent yet', 'अजून पाठवले नाही', 'अभी भेजा नहीं'],
  'refusedTag': ['Please check', 'कृपया तपासा', 'कृपया जाँचें'],
  'expected': ['Expected at {x}', 'अपेक्षित वेळ {x}', 'अपेक्षित समय {x}'],
  'hours': ['School time {x} to {y}', 'शाळेची वेळ {x} ते {y}', 'स्कूल का समय {x} से {y}'],
  'order': ['Order {x}', 'ऑर्डर {x}', 'ऑर्डर {x}'],
  'call': ['Call', 'फोन करा', 'फ़ोन करें'],
  'directions': ['Directions', 'रस्ता दाखवा', 'रास्ता दिखाएँ'],
  'route': ['Whole route in Google Maps', 'पूर्ण मार्ग Google Maps मध्ये', 'पूरा रास्ता Google Maps में'],
  'routeHelp': ['Google Maps shows the way to the next {x} schools, in order.', 'पुढच्या {x} शाळांचा रस्ता Google Maps मध्ये क्रमाने दिसेल.', 'अगले {x} स्कूलों का रास्ता Google Maps में क्रम से दिखेगा.'],
  'routeMore': ['Google Maps takes the next {x} schools at a time. Press again after them for the rest.', 'Google Maps एका वेळी पुढच्या {x} शाळा दाखवते. त्या झाल्यावर पुन्हा दाबा.', 'Google Maps एक बार में अगले {x} स्कूल दिखाता है. उनके बाद फिर दबाएँ.'],
  'cannotOpen': ['No app on this phone can open this.', 'या फोनवर हे उघडणारे ॲप नाही.', 'इस फ़ोन पर इसे खोलने वाला ऐप नहीं है.'],
  'toGive': ['To give', 'द्यायचे', 'देना है'],
  'givePads': ['Give pads', 'पॅड द्या', 'पैड दें'],
  'markNotServed': ['Could not give pads', 'पॅड देता आले नाहीत', 'पैड नहीं दे सके'],
  'givenLine': ['{x} pads given, {y} were left', '{x} पॅड दिले, {y} शिल्लक होते', '{x} पैड दिए, {y} बचे थे'],
  // delivery
  'padsLeft': ['Pads left from last month', 'मागील महिन्याचे शिल्लक पॅड', 'पिछले महीने के बचे पैड'],
  'padsLeftHelp': ['Count them. Enter 0 when none are left.', 'मोजा. काही शिल्लक नसल्यास ० टाका.', 'गिनें. कुछ न बचा हो तो 0 डालें.'],
  'padsGiven': ['Pads given now', 'आता दिलेले पॅड', 'अभी दिए गए पैड'],
  'padsGivenHelp': ['Planned: {x} pads. One packet has {y}.', 'नियोजित: {x} पॅड. एका पाकिटात {y}.', 'तय: {x} पैड. एक पैकेट में {y}.'],
  'photoHandover': ['Photo of the handover', 'पॅड देतानाचा फोटो', 'पैड देते समय की फोटो'],
  'photoReceipt': ['Photo of the signed receipt', 'सही केलेल्या पावतीचा फोटो', 'हस्ताक्षर की हुई रसीद की फोटो'],
  'takePhoto': ['Take photo', 'फोटो काढा', 'फोटो लें'],
  'takeAgain': ['Take again', 'पुन्हा काढा', 'फिर से लें'],
  'photoMissing': ['Take this photo', 'हा फोटो काढा', 'यह फोटो लें'],
  'cameraFailed': ['The camera could not be opened. Allow the camera in the phone settings.', 'कॅमेरा उघडला नाही. फोनच्या सेटिंगमध्ये कॅमेऱ्याला परवानगी द्या.', 'कैमरा नहीं खुला. फ़ोन की सेटिंग में कैमरे की अनुमति दें.'],
  'location': ['Location', 'ठिकाण', 'जगह'],
  'finding': ['Finding your location. This can take a minute.', 'तुमचे ठिकाण शोधत आहे. एक मिनिट लागू शकते.', 'आपकी जगह ढूँढ रहे हैं. एक मिनट लग सकता है.'],
  'atSchool': ['At the school, {x} m away', 'शाळेजवळ आहात, अंतर {x} मी', 'स्कूल के पास हैं, दूरी {x} मी'],
  'farFromSchool': ['{x} m from the school. You can save, but the Manager will check it.', 'शाळेपासून {x} मी दूर. जतन करता येईल, पण मॅनेजर तपासेल.', 'स्कूल से {x} मी दूर. सहेज सकते हैं, पर मैनेजर जाँच करेगा.'],
  'found': ['Location found', 'ठिकाण सापडले', 'जगह मिल गई'],
  'placeOff': ['Location is off. Turn it on.', 'फोनचे लोकेशन बंद आहे. ते चालू करा.', 'फ़ोन का लोकेशन बंद है. उसे चालू करें.'],
  'placeDenied': ['Allow this app to use the location.', 'या ॲपला लोकेशन वापरण्याची परवानगी द्या.', 'इस ऐप को लोकेशन की अनुमति दें.'],
  'placeNotFound': ['Location not found. Step outside, under the open sky, and try again.', 'ठिकाण सापडले नाही. बाहेर मोकळ्या जागेत जा आणि पुन्हा प्रयत्न करा.', 'जगह नहीं मिली. बाहर खुली जगह में जाएँ और फिर कोशिश करें.'],
  'tryAgain': ['Try again', 'पुन्हा प्रयत्न करा', 'फिर कोशिश करें'],
  'openSettings': ['Open settings', 'सेटिंग उघडा', 'सेटिंग खोलें'],
  'saveDelivery': ['Save delivery', 'वितरण जतन करा', 'वितरण सहेजें'],
  'savedDelivery': ['Delivery saved', 'वितरण जतन झाले', 'वितरण सहेजा गया'],
  'enterPads': ['Enter 0 to {x} pads', '० ते {x} पॅड टाका', '0 से {x} पैड डालें'],
  'wholePackets': ['Enter whole packets of {x}', '{x} च्या पूर्ण पाकिटांत टाका', '{x} के पूरे पैकेट में डालें'],
  'enterLeft': ['Enter the pads that are left, or 0', 'शिल्लक पॅड टाका, नसल्यास ०', 'बचे हुए पैड डालें, नहीं तो 0'],
  'useNotServed': ['Nothing was given: go back and choose "Could not give pads"', 'काहीच दिले नाही: मागे जा आणि "पॅड देता आले नाहीत" निवडा', 'कुछ नहीं दिया: पीछे जाएँ और "पैड नहीं दे सके" चुनें'],
  'checkForm': ['Please check what is marked in red.', 'लाल रंगातील माहिती तपासा.', 'लाल रंग की जानकारी जाँचें.'],
  // not served
  'whyNot': ['Why could the pads not be given?', 'पॅड का देता आले नाहीत?', 'पैड क्यों नहीं दे सके?'],
  'rClosed': ['School is closed', 'शाळा बंद आहे', 'स्कूल बंद है'],
  'rNobody': ['Nobody to receive the pads', 'पॅड घेण्यास कोणी नाही', 'पैड लेने वाला कोई नहीं'],
  'rRefused': ['School refused the pads', 'शाळेने पॅड घेतले नाहीत', 'स्कूल ने पैड नहीं लिए'],
  'rRoad': ['Road is blocked', 'रस्ता बंद आहे', 'रास्ता बंद है'],
  'rBreakdown': ['Vehicle broke down', 'गाडी बिघडली', 'गाड़ी ख़राब हो गई'],
  'rOther': ['Other reason', 'इतर कारण', 'दूसरा कारण'],
  'reasonShort': ['Write the reason in at least 3 letters', 'कारण किमान ३ अक्षरांत लिहा', 'कारण कम से कम 3 अक्षरों में लिखें'],
  'save': ['Save', 'जतन करा', 'सहेजें'],
  'cancel': ['Cancel', 'रद्द करा', 'रद्द करें'],
  'saved': ['Saved', 'जतन झाले', 'सहेजा गया'],
  // entries
  'entries': ['Saved entries', 'जतन केलेल्या नोंदी', 'सहेजी हुई प्रविष्टियाँ'],
  'noEntries': ['Everything has been sent.', 'सर्व नोंदी पाठवल्या आहेत.', 'सब कुछ भेज दिया गया है.'],
  'offline': ['No network. You can go on working.', 'नेटवर्क नाही. तुम्ही काम सुरू ठेवू शकता.', 'नेटवर्क नहीं है. आप काम जारी रख सकते हैं.'],
  'unsent': ['{x} not sent yet. Keep the app open when you have network.', '{x} पाठवायचे बाकी. नेटवर्क असताना ॲप उघडे ठेवा.', '{x} भेजना बाक़ी. नेटवर्क होने पर ऐप खुला रखें.'],
  'refused': ['{x} not accepted. Please check.', '{x} स्वीकारले नाही. कृपया तपासा.', '{x} स्वीकार नहीं हुआ. कृपया जाँचें.'],
  'sending': ['Sending…', 'पाठवत आहे…', 'भेज रहे हैं…'],
  'sendNow': ['Send now', 'आता पाठवा', 'अभी भेजें'],
  'whyRefused': ['The server did not accept this:', 'सर्व्हरने हे स्वीकारले नाही:', 'सर्वर ने इसे स्वीकार नहीं किया:'],
  'correct': ['Correct', 'दुरुस्त करा', 'सुधारें'],
  'remove': ['Remove', 'काढून टाका', 'हटाएँ'],
  'removeAsk': ['Remove this entry? Its photos are deleted too. This cannot be undone.', 'ही नोंद काढून टाकायची? तिचे फोटोही जातील. हे परत आणता येणार नाही.', 'यह प्रविष्टि हटाएँ? इसकी फोटो भी हट जाएँगी. यह वापस नहीं आएगी.'],
  'kStart': ['Trip started', 'फेरी सुरू केली', 'फेरी शुरू की'],
  'kDeliver': ['Pads given', 'पॅड दिले', 'पैड दिए'],
  'kNotServed': ['Pads not given', 'पॅड दिले नाहीत', 'पैड नहीं दिए'],
  // waste collection
  'cleaner': ['Cleaner', 'स्वच्छता कर्मचारी', 'सफ़ाई कर्मचारी'],
  'myWaste': ['Waste collection', 'कचरा गोळा करणे', 'कचरा इकट्ठा करना'],
  'noWork': ['You have no waste to collect now.', 'तुमच्याकडे आता कचरा गोळा करण्याचे काम नाही.', 'अभी आपके पास कचरा इकट्ठा करने का काम नहीं है.'],
  'noWasteYet': ['Connect to the network once to load your work.', 'काम पाहण्यासाठी एकदा नेटवर्क चालू करा.', 'काम देखने के लिए एक बार नेटवर्क चालू करें.'],
  'binsDone': ['{x} of {y} dustbins done', '{y} पैकी {x} कचरापेट्या झाल्या', '{y} में से {x} कूड़ेदान हो गए'],
  'finishedTag': ['Done', 'पूर्ण', 'पूरा'],
  'bin': ['Dustbin {x}', 'कचरापेटी {x}', 'कूड़ादान {x}'],
  'scan': ['Scan QR code', 'QR कोड स्कॅन करा', 'QR कोड स्कैन करें'],
  'aim': ['Hold the QR code of the dustbin inside the yellow frame', 'कचरापेटीवरील QR कोड पिवळ्या चौकटीत धरा', 'कूड़ेदान का QR कोड पीले चौकोर में रखें'],
  'typeCode': ['Type the code', 'कोड टाइप करा', 'कोड टाइप करें'],
  'codeLabel': ['The 12 letters below the QR code', 'QR कोडखालील १२ अक्षरे', 'QR कोड के नीचे के 12 अक्षर'],
  'nextStep': ['Next', 'पुढे', 'आगे'],
  'checking': ['Checking…', 'तपासत आहे…', 'जाँच रहे हैं…'],
  'noScanner': ['The camera cannot be used. Type the code, or allow the camera in the phone settings.', 'कॅमेरा वापरता येत नाही. कोड टाइप करा, किंवा फोनच्या सेटिंगमध्ये कॅमेऱ्याला परवानगी द्या.', 'कैमरा इस्तेमाल नहीं हो सकता. कोड टाइप करें, या फ़ोन की सेटिंग में कैमरे की अनुमति दें.'],
  'notLabel': ['This is not the code of a dustbin.', 'हा कचरापेटीचा कोड नाही.', 'यह कूड़ेदान का कोड नहीं है.'],
  'wrongLabel': ['This is not the code of a dustbin of this school. Check it and try again.', 'हा कोड या शाळेच्या कचरापेटीचा नाही. तपासून पुन्हा प्रयत्न करा.', 'यह कोड इस स्कूल के कूड़ेदान का नहीं है. जाँचकर फिर कोशिश करें.'],
  'unknownLabel': ['The phone does not know this code. It may be of another school, or the label is new. Try again with network.', 'फोनला हा कोड माहीत नाही. तो दुसऱ्या शाळेचा असेल किंवा लेबल नवीन असेल. नेटवर्क असताना पुन्हा प्रयत्न करा.', 'फ़ोन को यह कोड पता नहीं. यह दूसरे स्कूल का हो सकता है, या लेबल नया है. नेटवर्क होने पर फिर कोशिश करें.'],
  'cancelledLabel': ["This label was cancelled. Use the dustbin's new label.", 'हे लेबल रद्द झाले आहे. कचरापेटीवरील नवीन लेबल वापरा.', 'यह लेबल रद्द हो चुका है. कूड़ेदान का नया लेबल इस्तेमाल करें.'],
  'removedBin': ['This dustbin was removed.', 'ही कचरापेटी काढून टाकली आहे.', 'यह कूड़ादान हटा दिया गया है.'],
  'binEntered': ['This dustbin is already entered.', 'या कचरापेटीची नोंद आधीच झाली आहे.', 'इस कूड़ेदान की प्रविष्टि पहले ही हो चुकी है.'],
  'jobFinished': ['This work is already finished.', 'हे काम आधीच पूर्ण झाले आहे.', 'यह काम पहले ही पूरा हो चुका है.'],
  'jobNotYours': ['This work is not with you any more.', 'हे काम आता तुमच्याकडे नाही.', 'यह काम अब आपके पास नहीं है.'],
  'gotBags': ['Bags collected', 'कचरा घेतला', 'कचरा लिया'],
  'noWaste': ['No waste', 'कचरा नाही', 'कचरा नहीं'],
  'couldNot': ['Could not collect', 'कचरा घेता आला नाही', 'कचरा नहीं ले सके'],
  'howManyBags': ['How many bags?', 'किती पिशव्या?', 'कितनी थैलियाँ?'],
  'less': ['One less', 'एक कमी', 'एक कम'],
  'more': ['One more', 'एक जास्त', 'एक ज़्यादा'],
  'weight': ['Weight in kg', 'वजन, किलो', 'वज़न, किलो'],
  'weightHelp': ['Leave empty if not weighed. Example: 1.25', 'वजन केले नसेल तर रिकामे ठेवा. उदा. 1.25', 'वज़न न किया हो तो खाली छोड़ें. जैसे 1.25'],
  'weightWrong': ['Enter kg up to 500, for example 1.25', '५०० पर्यंत किलो लिहा, उदा. 1.25', '500 तक किलो लिखें, जैसे 1.25'],
  'photoBags': ['Photo of the bags', 'पिशव्यांचा फोटो', 'थैलियों की फोटो'],
  'withoutPlace': ['No location. It will be saved without it.', 'ठिकाण मिळाले नाही. त्याशिवाय जतन होईल.', 'जगह नहीं मिली. उसके बिना सहेजा जाएगा.'],
  'bagsLine': ['{x} bags', '{x} पिशव्या', '{x} थैलियाँ'],
  'bagLine': ['1 bag', '1 पिशवी', '1 थैली'],
  'kgLine': ['{x} kg', '{x} किलो', '{x} किलो'],
  'schoolDone': ['This school is finished. Take the bags to the hub.', 'या शाळेचे काम पूर्ण झाले. पिशव्या केंद्रावर घेऊन जा.', 'इस स्कूल का काम पूरा हुआ. थैलियाँ हब पर ले जाएँ.'],
  'schoolDoneNoBags': ['This school is finished.', 'या शाळेचे काम पूर्ण झाले.', 'इस स्कूल का काम पूरा हुआ.'],
  'whyMissed': ['Why could the waste not be collected?', 'कचरा का घेता आला नाही?', 'कचरा क्यों नहीं ले सके?'],
  'wClosed': ['The school is closed', 'शाळा बंद आहे', 'स्कूल बंद है'],
  'wLocked': ['The washroom is locked', 'शौचालयाला कुलूप आहे', 'शौचालय में ताला है'],
  'wBroken': ['The dustbin is broken', 'कचरापेटी खराब आहे', 'कूड़ादान ख़राब है'],
  'wGone': ['The dustbin is not there', 'कचरापेटी जागेवर नाही', 'कूड़ादान अपनी जगह पर नहीं है'],
  'kBags': ['Waste collected', 'कचरा घेतला', 'कचरा लिया'],
  'kNoWaste': ['No waste in the dustbin', 'कचरापेटीत कचरा नाही', 'कूड़ेदान में कचरा नहीं'],
  'kMissed': ['Waste not collected', 'कचरा घेतला नाही', 'कचरा नहीं लिया'],
  'sPhotoGone': ['A photo of this entry is missing on the phone. Take it again.', 'या नोंदीचा फोटो फोनवर सापडत नाही. तो पुन्हा काढा.', 'इस प्रविष्टि की फोटो फ़ोन पर नहीं मिली. उसे फिर से लें.'],
  // one job at a time
  'hello': ['Hello', 'नमस्कार', 'नमस्ते'],
  'nextWork': ['Next work', 'पुढचे काम', 'अगला काम'],
  'startWork': ['Start work', 'काम सुरू करा', 'काम शुरू करें'],
  'afterThis': ['After this: {x}', 'यानंतर: {x}', 'इसके बाद: {x}'],
  'all': ['All', 'सर्व', 'सभी'],
  'allWork': ['All work', 'सर्व काम', 'सारा काम'],
  'workDone': ['{x} of {y} done', '{y} पैकी {x} पूर्ण', '{y} में से {x} पूरे'],
  'dayDone': ['Your work is done', 'तुमचे काम पूर्ण झाले', 'आपका काम पूरा हुआ'],
  'trip': ['Trip', 'फेरी', 'फेरी'],
  'schools': ['{x} schools', '{x} शाळा', '{x} स्कूल'],
  'oneSchool': ['1 school', '1 शाळा', '1 स्कूल'],
  'binsLine': ['{x} dustbins', '{x} कचरापेट्या', '{x} कूड़ेदान'],
  'binLine': ['1 dustbin', '1 कचरापेटी', '1 कूड़ादान'],
  'whichBin': ['Which dustbin?', 'कोणती कचरापेटी?', 'कौन सा कूड़ादान?'],
  'noneLeft': ['None left', 'काही शिल्लक नाही', 'कुछ नहीं बचा'],
  'notWeighed': ['Not weighed', 'वजन केले नाही', 'वज़न नहीं किया'],
  'isRight': ['Is this right?', 'हे बरोबर आहे का?', 'क्या यह सही है?'],
  'sendsLater': ['Will be sent when there is network', 'नेटवर्क आल्यावर पाठवले जाईल', 'नेटवर्क आने पर भेजा जाएगा'],
  'sent': ['Sent', 'पाठवले', 'भेज दिया'],
  'nextSchool': ['Next school', 'पुढची शाळा', 'अगला स्कूल'],
  'nextBin': ['Next dustbin', 'पुढची कचरापेटी', 'अगला कूड़ादान'],
  'ok': ['OK', 'ठीक आहे', 'ठीक है'],
  // answers of the server that a person can act on
  'sChanged': ['The plan of this school was changed. Look at the numbers and save again.', 'या शाळेचे नियोजन बदलले आहे. संख्या पाहा आणि पुन्हा जतन करा.', 'इस स्कूल की योजना बदली है. संख्या देखें और फिर सहेजें.'],
  'sAnswered': ['This school was already answered, perhaps by your colleague.', 'या शाळेची नोंद आधीच झाली आहे, कदाचित तुमच्या सहकाऱ्याने केली.', 'इस स्कूल की प्रविष्टि पहले ही हो चुकी है, शायद आपके साथी ने की.'],
  'sTakenBack': ['The hub has already taken back the pads of this trip.', 'हबने या फेरीचे पॅड आधीच परत घेतले आहेत.', 'हब ने इस फेरी के पैड पहले ही वापस ले लिए हैं.'],
  'sNotLoaded': ['The hub must load the pads for this trip first.', 'आधी हबने या फेरीचे पॅड भरले पाहिजेत.', 'पहले हब को इस फेरी के पैड भरने होंगे.'],
  'sNotYours': ['This trip is no longer yours.', 'ही फेरी आता तुमची नाही.', 'यह फेरी अब आपकी नहीं है.'],
};

const _answers = {
  'photoGone': 'sPhotoGone',
  'Someone else changed this. Reload and try again.': 'sChanged',
  'This school is no longer waiting on this trip.': 'sAnswered',
  'The pads of this trip were already taken back.': 'sTakenBack',
  'The hub must load the pads for this trip first.': 'sNotLoaded',
  'This trip is not loaded.': 'sNotLoaded',
  'Trip not found': 'sNotYours',
  'Stop not found': 'sNotYours',
  'This is not the code of a dustbin of this school. Check it and try again.': 'wrongLabel',
  "This label was cancelled. Use the dustbin's new label.": 'cancelledLabel',
  'This dustbin was removed.': 'removedBin',
  'This dustbin is already entered.': 'binEntered',
  'This request is finished.': 'jobFinished',
  'Request not found': 'jobNotYours',
};

/// The reasons that can be chosen. The server gets the English text, for the Manager.
const reasons = ['rClosed', 'rNobody', 'rRefused', 'rRoad', 'rBreakdown'];
const wasteReasons = ['wClosed', 'wLocked', 'wBroken', 'wGone'];

enum Lang {
  mr('मराठी'),
  hi('हिंदी'),
  en('English');

  const Lang(this.label);
  final String label;
}

class Texts extends ChangeNotifier {
  Texts([this._lang = Lang.mr]);
  Lang _lang;
  Lang get lang => _lang;
  set lang(Lang l) {
    if (l == _lang) return;
    _lang = l;
    notifyListeners();
  }

  String call(String key, [Object? x, Object? y]) {
    final all = texts[key]!;
    return all[switch (_lang) { Lang.en => 0, Lang.mr => 1, Lang.hi => 2 }].replaceAll('{x}', '$x').replaceAll('{y}', '$y');
  }

  /// A reason of the server, in the person's language when it is a known one.
  String answer(String text) => _answers.containsKey(text) ? this(_answers[text]!) : text;

  /// A chosen reason comes back from the server in English.
  String reason(String text) {
    final known = [...reasons, ...wasteReasons].where((k) => texts[k]!.first == text).firstOrNull;
    return known == null ? text : this(known);
  }
}

String englishReason(String key) => texts[key]!.first;
