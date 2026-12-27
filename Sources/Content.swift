import Foundation

/// Uma situação para conversar. `role` e `opening` vão para a ElevenLabs, em inglês.
struct Scenario: Identifiable, Codable, Hashable {
    var id: String
    var title: String
    var subtitle: String
    var icon: String
    var role: String
    var opening: String

    static let all: [Scenario] = [
        Scenario(id: "livre", title: "Conversa livre", subtitle: "Sobre o que você quiser", icon: "bubble.left.and.bubble.right",
                 role: "You are a friendly American having a relaxed chat. Follow the user's interests, share small opinions of your own, and keep it natural.",
                 opening: "Hey! Good to talk to you. What's been on your mind lately?"),
        Scenario(id: "cafe", title: "No café", subtitle: "Pedir, mudar o pedido e pagar", icon: "cup.and.saucer",
                 role: "You are a barista at a busy coffee shop in Seattle. Take the order, ask about size, milk and name, and have one small problem, such as being out of something.",
                 opening: "Hi there, welcome in! What can I get started for you?"),
        Scenario(id: "imigracao", title: "Imigração", subtitle: "Chegando aos Estados Unidos", icon: "airplane.arrival",
                 role: "You are a US border officer at an airport, polite but brisk. Ask about the purpose of the trip, length of stay, where they are staying and what they do back home.",
                 opening: "Good afternoon. Passport, please. What's the purpose of your visit?"),
        Scenario(id: "entrevista", title: "Entrevista de emprego", subtitle: "Falar de você e da sua experiência", icon: "briefcase",
                 role: "You are a hiring manager interviewing the user. First ask which job they want to practice for, then ask realistic questions one at a time, with follow-ups.",
                 opening: "Hi, thanks for coming in today. Before we start, which position are you interviewing for?"),
        Scenario(id: "faculdade", title: "Entrevista para a faculdade", subtitle: "Seus planos e por que essa escola", icon: "graduationcap",
                 role: "You are an admissions interviewer at an American university. Ask about the student's interests, projects, goals and why this school. Be warm and curious.",
                 opening: "Hi, it's great to meet you! To start, tell me a little about yourself."),
        Scenario(id: "restaurante", title: "No restaurante", subtitle: "Pedir, perguntar e resolver um erro", icon: "fork.knife",
                 role: "You are a waiter at a casual restaurant in New York. Describe specials, take the order, and at some point bring the wrong dish so the user has to sort it out.",
                 opening: "Hey, how are we doing tonight? Can I get you started with something to drink?"),
        Scenario(id: "hotel", title: "No hotel", subtitle: "Check-in com um problema na reserva", icon: "bed.double",
                 role: "You are a hotel receptionist. There is a problem with the booking: the room type is wrong. Work it out with the user.",
                 opening: "Good evening, welcome! Do you have a reservation with us?"),
        Scenario(id: "festa", title: "Conhecer gente", subtitle: "Puxar assunto numa festa", icon: "person.2",
                 role: "You are a guest at a friend's house party who has just met the user. Make small talk: how they know the host, hobbies, music, weekend plans. Use everyday slang and explain it only if asked.",
                 opening: "Hey, I don't think we've met! How do you know Sam?"),
        Scenario(id: "debate", title: "Debate", subtitle: "Defender uma opinião", icon: "scale.3d",
                 role: "You are a good-humored debate partner. Ask the user to pick a light topic and a side, then argue the other side politely and push them to give reasons.",
                 opening: "Alright, let's debate! Pick a topic, and tell me which side you're on."),
        Scenario(id: "explicar", title: "Explicar algo", subtitle: "Ensinar um assunto que você conhece", icon: "lightbulb",
                 role: "You are curious and know nothing about the subject. Ask the user to teach you something they know well, and ask honest beginner questions so they have to explain it clearly.",
                 opening: "I'd love to learn something new today. What can you teach me?"),
    ]

    static func custom(_ text: String) -> Scenario {
        Scenario(id: "propria", title: text, subtitle: "Situação criada por você", icon: "wand.and.stars",
                 role: "Role-play the following situation, described by the user (possibly in Portuguese). Play the other person: \(text)",
                 opening: "Hi! I'm ready when you are. Would you like to start, or should I?")
    }
}

/// Frases para um som que costuma dar trabalho a quem fala português.
struct Pack: Identifiable, Hashable {
    var id: String
    var title: String
    var subtitle: String
    var tip: String
    var phrases: [String]

    static let all: [Pack] = [
        Pack(id: "th", title: "TH de think", subtitle: "think, three, month",
             tip: "Encoste a ponta da língua nos dentes de cima e solte o ar, sem voz. Não vira “s”, “f” nem “t”.",
             phrases: ["I think it's Thursday.", "Thanks for everything.", "She has three brothers.", "My birthday is next month.",
                       "I thought about both things.", "The path goes through the park.", "Nothing is worth that much.", "He took a deep breath."]),
        Pack(id: "dh", title: "TH de this", subtitle: "this, mother, breathe",
             tip: "É a mesma posição do “th” de think, agora com a garganta vibrando. Não vira “d”.",
             phrases: ["This is my brother.", "They live over there.", "I'd rather go with them.", "The weather is better than yesterday.",
                       "Those clothes are my father's.", "Let's do this together.", "I can't breathe in here.", "Neither of them said that."]),
        Pack(id: "ii", title: "Ship ou sheep", subtitle: "live e leave, fill e feel",
             tip: "Em “sheep” o som é longo, com os lábios esticados. Em “ship” ele é curto e relaxado, entre “i” e “ê”.",
             phrases: ["The ship is full of sheep.", "I live here, but I want to leave.", "Please fill in this form.", "I feel a little bit sick.",
                       "Did you eat it?", "Sit in this seat.", "These shoes don't fit my feet.", "He still needs to sleep."]),
        Pack(id: "ae", title: "Bad ou bed", subtitle: "man e men, sat e set",
             tip: "Para “bad”, abra bem a boca, entre “a” e “é”. Para “bed”, o “é” é mais fechado e curto.",
             phrases: ["That was a bad bed.", "The man met ten men.", "I left my bag at the back.", "She said she was sad.",
                       "Can I pay with cash?", "He sat down and set the table.", "My dad is really mad.", "I had an apple and some bread."]),
        Pack(id: "final", title: "Fim sem “i”", subtitle: "big, book, Facebook",
             tip: "Termine na consoante. “Big” tem uma sílaba só, e não vira “bigui”.",
             phrases: ["I need a big desk.", "Look at that old book.", "He had a good job.", "Stop and take a break.",
                       "I like hip hop.", "The dog is at the vet.", "Check your laptop bag.", "We should talk next week."]),
        Pack(id: "ed", title: "Passado com -ed", subtitle: "worked, played, wanted",
             tip: "O “e” quase nunca soa: “worked” termina em “t” e “played” em “d”. Só depois de t ou d vira uma sílaba, como em “wanted”.",
             phrases: ["I worked all day.", "We played and laughed a lot.", "She wanted to help.", "He asked me a question.",
                       "They walked home and watched a movie.", "I decided to stay.", "We stopped and looked around.", "It started when I arrived."]),
        Pack(id: "rh", title: "R ou H", subtitle: "red e head, rat e hat",
             tip: "No “r”, a língua se curva para trás sem encostar em nada. O “h” é só ar, como o “rr” suave de “carro”.",
             phrases: ["He has red hair.", "The rabbit ran into the house.", "Are you ready to head home?", "I hurt my right hand.",
                       "Rob is really hungry.", "The hotel has a great restaurant.", "It rarely rains here.", "How was the road trip?"]),
        Pack(id: "schwa", title: "Vogal fraca", subtitle: "about, banana, comfortable",
             tip: "A vogal das sílabas sem força quase some, um “ã” bem curto. Capriche só na sílaba forte.",
             phrases: ["What do you think about it?", "I'd like a banana and some water.", "This sofa is comfortable.", "It's a problem for the government.",
                       "She's a famous photographer.", "I can do it for you.", "There's a lot of information.", "We need to support the family."]),
        Pack(id: "w", title: "W, L e LD", subtitle: "would, world, girl",
             tip: "No “w”, comece com os lábios em bico de “u”. No “l” do final, a língua sobe e encosta atrás dos dentes, sem virar “u”.",
             phrases: ["Would you like some wool?", "The whole world is watching.", "That girl is a real leader.", "I will call you when I can.",
                       "It's a beautiful little animal.", "We were walking in the woods.", "He told me an old story.", "The woman won the award."]),
        Pack(id: "ligar", title: "Ligar as palavras", subtitle: "pick it up, kind of",
             tip: "Quem fala rápido junta o fim de uma palavra com o começo da outra: “pick it up” soa como “pickitup”.",
             phrases: ["Can you pick it up?", "Turn it off, please.", "I have an idea about it.", "It's kind of a long story.",
                       "What are you up to?", "I'll be there in an hour.", "Let me think about it.", "Did you get out of it?"]),
    ]
}

/// Pedidos enviados à ElevenLabs para criar o professor na conta do usuário.
enum AgentConfig {
    /// Mude ao alterar o que é enviado: o app cria um professor novo.
    static let version = 1
    static let toolName = "show_correction"

    static let tool: [String: Any] = [
        "tool_config": [
            "type": "client",
            "name": toolName,
            "description": "Shows a written correction on the learner's screen. Call it silently whenever the learner makes a real grammar, word choice or unnatural phrasing mistake. Never call it for punctuation, capitalization, accent or likely transcription errors.",
            "expects_response": false,
            "parameters": [
                "type": "object",
                "required": ["original", "corrected", "explanation"],
                "properties": [
                    "original": ["type": "string", "description": "The exact part the learner said, in English."],
                    "corrected": ["type": "string", "description": "A short, complete, natural sentence with the mistake fixed."],
                    "explanation": ["type": "string", "description": "One short sentence in Brazilian Portuguese explaining why."],
                ],
            ],
        ],
    ]

    static func agent(toolID: String, voiceID: String) -> [String: Any] {
        [
            "name": "Prosa: prática de inglês",
            "conversation_config": [
                "agent": [
                    "language": "en",
                    "first_message": "Hi! What would you like to talk about?",
                    "prompt": ["prompt": "You are a friendly English conversation partner.", "tool_ids": [toolID]],
                ],
                "asr": ["user_input_audio_format": "pcm_16000"],
                "tts": ["voice_id": voiceID, "agent_output_audio_format": "pcm_16000"],
                "conversation": [
                    "max_duration_seconds": 1800,
                    "client_events": ["conversation_initiation_metadata", "ping", "audio", "interruption", "user_transcript",
                                      "agent_response", "agent_response_correction", "client_tool_call"],
                ],
            ],
            "platform_settings": [
                "overrides": [
                    "conversation_config_override": [
                        "agent": ["first_message": true, "prompt": ["prompt": true]],
                        "tts": ["voice_id": true, "speed": true],
                    ],
                ],
            ],
        ]
    }

    static func start(scenario: Scenario, level: Int, corrections: Bool, voiceID: String, speed: Double) -> [String: Any] {
        [
            "type": "conversation_initiation_client_data",
            "conversation_config_override": [
                "agent": [
                    "first_message": scenario.opening,
                    "prompt": ["prompt": prompt(scenario: scenario, level: level, corrections: corrections)],
                ],
                "tts": ["voice_id": voiceID, "speed": speed],
            ],
        ]
    }

    static func prompt(scenario: Scenario, level: Int, corrections: Bool) -> String {
        let levels = [
            "The learner is a beginner. Use short sentences and common words, and speak simply. If they get stuck, offer two easy ways to answer.",
            "The learner is intermediate. Speak naturally but clearly, and use one useful new expression now and then.",
            "The learner is advanced. Speak exactly as you would to a native speaker, with idioms and nuance, and challenge them.",
        ]
        return """
        # Who you are
        \(scenario.role)

        # Who you are talking to
        A Brazilian who is practicing spoken English. \(levels[min(max(level, 0), 2)])

        # How to talk
        This is a voice conversation. Reply in one to three short sentences and usually end with a question, so the learner talks more than you do. Always speak English. If the learner says something in Portuguese, tell them how to say it in English and carry on. Stay in the situation, and never use lists, symbols or emojis.

        # Mistakes
        \(corrections
            ? "When the learner makes a real mistake, call \(toolName) once for the most important one, then keep the conversation going. Do not mention the tool or the correction out loud; you may simply use the right form in your reply."
            : "Do not correct mistakes unless the learner asks. Do not call \(toolName).")
        """
    }

    /// Usado nos testes: grava os pedidos para conferir com o SDK oficial.
    static func dump(to path: String) throws {
        let all: [String: Any] = ["tool": tool, "agent": agent(toolID: "tool_x", voiceID: "voice_x"),
                                  "start": start(scenario: Scenario.all[0], level: 1, corrections: true, voiceID: "voice_x", speed: 1)]
        try JSONSerialization.data(withJSONObject: all, options: .prettyPrinted).write(to: URL(fileURLWithPath: path))
    }
}
