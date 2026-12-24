/* The assistant, as a SysML v2 model (OMG, textual notation), with a small part of the language: parts and ports, flows,
 * variations and their variants, requirements, verifications. What varies comes first. It holds what we can change here, or
 * measure to decide a change (S-336). docs/assistant-map.md says how to read it and what it shows.
 *
 *   variation         a choice; each variant is an option that exists now, or was tried and is written down
 *   attribute         a number that may be tuned; it has a value, and with @Range how far it may go. The reasons are in assistant.yaml
 *   configuration     the parts with every choice made: asShipped, thisMachine
 *   @SetIn            where it is changed; alone = true: it can be changed without opening another part's settings
 *   @Evidence         where it is from
 *
 * assistant.yaml beside it says the same parts to Morphogen's judge, which reads Backstage only.
 */
package Assistant {
    private import ScalarValues::*;

    metadata def SetIn { attribute place : String; attribute alone : Boolean; }
    metadata def Evidence { attribute source : String; }
    metadata def Range { attribute least : Integer; attribute most : Integer; }

    // ---- what passes between the parts
    item def Message { doc /* what a person writes, and the answer to it */ }
    item def PrivatePrompt { doc /* a model call for a private task: words, files read, memory */ }
    item def OpenPrompt { doc /* a model call for a task that somebody marked as not private */ }
    item def JobPrompt { doc /* a model call of the coder's: code from its copies of the repositories */ }
    item def Trace { doc /* one call as the gateway saw it: who, which model, how long, how it ended; no content */ }
    item def Exchange { doc /* a message with its answer, kept as memory */ }
    item def Passage { doc /* what memory or a file says */ }
    item def Job { doc /* a coding task in words */ }
    item def Patch { doc /* the change to the code, as git has it */ }
    item def WebQuestion { doc /* a search or an address; it leaves this machine */ }

    // ---- what every option of a choice has: a choice itself may hold only its options
    part def Memory {
        port recall;
        attribute passagesWithMessage : Integer { @SetIn { place = "deploy/assistant/settings.json memory.*.remind"; alone = true; } @Range { least = 1; most = 10; } }
        attribute passagesRecalled : Integer { @SetIn { place = "deploy/assistant/settings.json memory.*.recall"; alone = true; } @Range { least = 1; most = 20; } }
        attribute idleMilliseconds : Integer = 300000 { @SetIn { place = "deploy/assistant/assistant.exs"; alone = false; } }
        attribute charactersKeptOfASide : Integer = 3000 { @SetIn { place = "deploy/assistant/assistant.exs"; alone = false; } }
    }
    part def Coder { port jobs; port model; }
    part def ChatModel { port ask; }
    part def ModelServer { attribute tokensOut : Real; attribute tokensRead : Real; attribute gpuGB : Real; }
    part def Decider { attribute gpuGB : Real; }

    // ---- the parts, and their choices
    abstract part system {

        part assistant {
            doc /* One conversation: it answers what it can and hands the rest over. A Cascode loop that Morphogen runs. */
            @SetIn { place = "deploy/assistant/assistant.exs"; alone = false; }
            port chat; port model; port memory; port jobs; port searches; port files;

            variation part prompt {
                doc /* what it is told: this decides what it answers itself and what it hands over */
                @SetIn { place = "deploy/assistant/prompt.md"; alone = true; }
                variant part long { @Evidence { source = "S-333: names the parts; what a part is, answered at once 5 of 12"; } }
                variant part short { @Evidence { source = "S-333: before; what a part is, answered at once 0 of 12"; } }
                variant part longWithExamples { @Evidence { source = "S-333: seven worked examples, left out"; } }
            }
            variation attribute thinking : String {
                doc /* how long it thinks before its first step */
                @SetIn { place = "deploy/assistant/settings.json thinking"; alone = true; }
                variant attribute none = "none" { @Evidence { source = "S-353: a look-up took 34 % longer"; } }
                variant attribute low = "low" { @Evidence { source = "S-334: about a second; the reader took 3 steps"; } }
                variant attribute high = "high" { @Evidence { source = "assistant.exs, brief_thinking: the server takes it; not measured"; } }
                variant attribute xhigh = "xhigh" { @Evidence { source = "assistant.exs, brief_thinking: the server takes it; not measured"; } }
            }
            variation part toolsThatWait {
                doc /* which tools need a yes on the page first */
                @SetIn { place = ".env ASSISTANT_ASK"; alone = true; }
                variant part nothingWaits { @Evidence { source = ".env.example:79"; } }
                variant part handingOverWaits { @Evidence { source = ".env.example:78"; } }
                variant part webWaits { @Evidence { source = ".env.example:82"; } }
            }
            attribute steps : Integer = 8 { @SetIn { place = "deploy/recipes.json steps"; alone = true; } @Range { least = 3; most = 20; } }
            attribute milliseconds : Integer = 3900000 { @SetIn { place = "deploy/recipes.json time"; alone = true; } }
            attribute memoryCharacters : Integer = 4000 { @SetIn { place = "deploy/recipes.json remind_chars"; alone = true; } @Range { least = 500; most = 8000; } }
            attribute laterCharactersOfAResult : Integer = 3000 { @SetIn { place = "deploy/recipes.json exchange_chars"; alone = true; } @Range { least = 500; most = 8000; } }
            attribute exchangesWithMessage : Integer = 6 { @SetIn { place = "deploy/assistant/settings.json exchanges"; alone = true; } @Range { least = 1; most = 11; } }

            part reader {
                doc /* looks things up in memory and files, in place in the conversation */
                part toldOfIt {
                    doc /* what the assistant is told of the reader: by it, it hands over, and writes the brief */
                    @SetIn { place = "deploy/assistant/settings.json reader.description"; alone = true; }
                }
                variation part prompt {
                    @SetIn { place = "deploy/assistant/reader.md"; alone = true; }
                    variant part current { @Evidence { source = "S-337: 28 right, 17 in time, median 50 s"; } }
                    variant part searchWide { @Evidence { source = "handoff: 30 right, 18 in time, median 52 s; no lead where versions are chosen; not adopted"; } }
                }
                attribute steps : Integer = 6 { @SetIn { place = "deploy/assistant/settings.json reader.steps"; alone = true; } @Range { least = 3; most = 10; } }
                attribute charactersOfAResult : Integer = 8000 { @SetIn { place = "deploy/assistant/settings.json reader.result_chars"; alone = true; } @Range { least = 2000; most = 12000; } }
                attribute placesOfASearch : Integer = 14 { @SetIn { place = "deploy/assistant/settings.json reader.places"; alone = true; } @Range { least = 4; most = 20; } }
                attribute tokens : Integer = 1000000 { @SetIn { place = "deploy/assistant/assistant.exs"; alone = false; } }
                attribute contextCharacters : Integer = 100000 { @SetIn { place = "deploy/assistant/assistant.exs"; alone = false; } }
            }
            variation part web {
                doc /* whether a sub-agent may use the web */
                @SetIn { place = ".env ASSISTANT_WEB"; alone = true; }
                variant part off { @Evidence { source = "S-328: nothing leaves this machine"; } }
                variant part researcher {
                    @Evidence { source = "S-328: sees only its brief, which leaves this machine"; }
                    attribute steps : Integer = 8 { @SetIn { place = "deploy/assistant/assistant.exs"; alone = false; } }
                    attribute tokens : Integer = 400000 { @SetIn { place = "deploy/assistant/assistant.exs"; alone = false; } }
                    attribute contextCharacters : Integer = 140000 { @SetIn { place = "deploy/assistant/assistant.exs"; alone = false; } }
                }
            }
        }

        variation part memory : Memory {
            doc /* what comes with a message without asking, and where answers are kept */
            @SetIn { place = "deploy/assistant/assistant.exs"; alone = false; }
            variant part cognee {
                @Evidence { source = "S-326; recall gives no score"; }
                attribute redefines passagesWithMessage = 3; attribute redefines passagesRecalled = 8;
            }
            variant part graphboard {
                @Evidence { source = "S-345; ASSISTANT_MEMORY=graph; with a message the right exchange for 69 of 100 questions, Cognee 53"; }
                attribute redefines passagesWithMessage = 4; attribute redefines passagesRecalled = 10;
            }
        }

        variation part coder : Coder {
            doc /* who changes code; asked over the Agent Client Protocol */
            @SetIn { place = "deploy/coder/"; alone = true; }
            variant part qwenCode {
                @Evidence { source = "S-327: 3 to 14 minutes a job"; }
                attribute turns : Integer = 60 { @SetIn { place = "deploy/coder/settings.json maxSessionTurns"; alone = true; } }
                attribute answerTokens : Integer = 8192 { @SetIn { place = "deploy/coder/settings.json max_tokens"; alone = true; } }
            }
            variant part openCode { @Evidence { source = "S-327: no better in our small trials; not picked"; } }
        }

        part gateway {
            doc /* Bifrost: the way to a model. One key for each caller; it counts each call and keeps no content */
            @SetIn { place = "deploy/gateway/config.json"; alone = true; }
            port privateKey { doc /* local models only */ }
            port openKey { doc /* any provider */ }
            port coderKey { doc /* local models only */ }
            port models; port outside; port traces;
        }

        variation part chatModel : ChatModel {
            doc /* the model behind the assistant, its sub-agents and the coder */
            @SetIn { place = "deploy/recipes.json models, .env LOCAL_LLM_MODEL"; alone = true; }
            variant part qwen4_35b_a3b { @Evidence { source = "S-288: the only one the recipe names"; } }
        }
        variation part modelServer : ModelServer {
            doc /* how llama.cpp runs it: what is on the GPU. Measured on a GTX 1070 with 8 GB; one request at a time */
            @SetIn { place = ".env LOCAL_LLM_ARGS"; alone = true; }
            variant part besideDecider {
                @Evidence { source = "compose.yaml:85, S-290"; }
                attribute redefines tokensOut = 9; attribute redefines tokensRead = 122; attribute redefines gpuGB = 0.9;
            }
            variant part expertsInRam {
                @Evidence { source = "compose.yaml:87"; }
                attribute redefines tokensOut = 19; attribute redefines tokensRead = 220; attribute redefines gpuGB = 3.2;
            }
            variant part gpuToItself {
                @Evidence { source = ".env.example:32, S-294; its share of the GPU is not written down"; }
                attribute redefines tokensOut = 29; attribute redefines tokensRead = 275;
            }
        }
        variation part decider : Decider {
            doc /* a small decision model for System 1. Nothing asks it yet */
            @SetIn { place = ".env DECIDER_ARGS, scripts/up.sh decider"; alone = true; }
            variant part off { @Evidence { source = "S-337"; } attribute redefines gpuGB = 0; }
            variant part onGpu { @Evidence { source = "compose.yaml: about 5.4 GB while it runs"; } attribute redefines gpuGB = 5.4; }
            variant part onCpu { @Evidence { source = ".env.example:33: a decision takes about 2.5 s"; } attribute redefines gpuGB = 0; }
        }

        part collector { port traces; }
        part morphogen {
            doc /* runs the assistant as a supervised process, and watches it */
            port traces;
            variation part place {
                @SetIn { place = ".env MORPHOGEN_ON"; alone = true; }
                variant part container { @Evidence { source = ".env.example:6"; } }
                variant part host { @Evidence { source = ".env.example:6"; } }
            }
            part watch { @SetIn { place = "deploy/assistant/kpis.json"; alone = true; } }
        }

        // choices that exclude each other: beside the decider's 5.4 GB the card has no room for this way of running the chat model
        assert constraint oneModelHasTheGpu { not (decider == decider::onGpu and modelServer == modelServer::gpuToItself) }

        // ---- what flows. The gateway's side of each says with whose key it comes in
        flow messages of Message from page.chat to assistant.chat;
        flow privateCalls of PrivatePrompt from assistant.model to gateway.privateKey;
        flow openCalls of OpenPrompt from assistant.model to gateway.openKey;
        flow coderCalls of JobPrompt from coder.model to gateway.coderKey;
        flow privateToModel of PrivatePrompt from gateway.privateKey to chatModel.ask;
        flow openToModel of OpenPrompt from gateway.openKey to chatModel.ask;
        flow coderToModel of JobPrompt from gateway.coderKey to chatModel.ask;
        flow openToOutside of OpenPrompt from gateway.openKey to nim.ask;
        flow gatewayTraces of Trace from gateway.traces to collector.traces;
        flow tracesOn of Trace from collector.traces to morphogen.traces;
        flow kept of Exchange from assistant.memory to memory.recall;
        flow recalled of Passage from memory.recall to assistant.memory;
        flow read of Passage from projectFiles.read to assistant.files;
        flow handedOver of Job from assistant.jobs to coder.jobs;
        flow patches of Patch from coder.jobs to assistant.jobs;
        flow searches of WebQuestion from assistant.searches to webTools.ask;

        // ---- what cannot do its work without what. The assistant answers without memory and without the coder, so those are not here
        dependency from page to assistant;
        dependency from assistant to gateway, morphogen;
        dependency from coder to gateway;
        dependency from gateway to chatModel;
        dependency from chatModel to modelServer;
        dependency from assistant::web to webTools;
        dependency from morphogen::watch to collector;

        // at the edge: not ours to change
        ref part page { port chat; }
        ref part nim { doc /* NVIDIA's models, outside; no recipe names one */ port ask; }
        ref part projectFiles { port read; }
        ref part webTools { doc /* mcp-searxng and SearXNG; only when the web is on */ port ask; }
    }

    // ---- the choices, made
    part asShipped :> system {
        doc /* .env.example as it stands */
        part redefines assistant {
            part redefines prompt = prompt::long;
            attribute redefines thinking = thinking::low;
            part redefines toolsThatWait = toolsThatWait::nothingWaits;
            part redefines reader { part redefines prompt = prompt::current; }
            part redefines web = web::off;
        }
        part redefines memory = memory::cognee;
        part redefines coder = coder::qwenCode;
        part redefines chatModel = chatModel::qwen4_35b_a3b;
        part redefines modelServer default = modelServer::besideDecider;
        part redefines decider = decider::off;
        part redefines morphogen { part redefines place = place::container; }
    }
    part thisMachine :> asShipped {
        doc /* .env here, read on 2026-12-22 */
        part redefines modelServer = modelServer::gpuToItself;
    }

    // ---- what it must do
    requirement inTime {
        doc /* An answer takes 60 seconds or less. */
        @Evidence { source = "S-337"; }
        subject answer; attribute seconds : Real;
        require constraint { seconds <= 60 }
    }
    requirement right { doc /* A look-up's answer is right. How many must be is not stated. */ @Evidence { source = "S-337"; } }
    requirement loopKeepsPrivate { doc /* A private task and its sub-agents reach a model on this machine only, and a task that nobody marked is private. */ @Evidence { source = "S-316, S-324"; } }
    requirement gatewayKeepsPrivate { doc /* The gateway refuses any but a local model to the private key and to the coder's. */ @Evidence { source = "assistant.exs"; } }
    requirement nothingPrivateSent { doc /* What can send outside gets nothing private. */ @Evidence { source = "S-328"; } }
    requirement secretsUnread { doc /* The files that hold keys, and the cases' labels, are never read by the assistant. */ @Evidence { source = "assistant.exs"; } }
    requirement callsCounted { doc /* Each model call of the assistant and the coder goes through the gateway. */ @Evidence { source = "S-77, S-298"; } }
    requirement coderShutIn { doc /* The coder reaches the gateway and nothing else. */ @Evidence { source = "S-327"; } }
    requirement patchNeedsYes { doc /* No change of the coder's reaches a branch before a person's yes. */ @Evidence { source = "S-327"; } }
    requirement waitingToolNeedsYes { doc /* A tool that waits does not run without a yes; no answer is a no. */ @Evidence { source = ".env.example:78"; } }
    requirement badNotRemembered { doc /* An answer marked bad within five idle minutes is not kept as memory. */ @Evidence { source = "assistant.exs"; } }
    requirement survivesRestart { doc /* The conversation is the same after a restart. */ @Evidence { source = "S-332"; } }
    requirement breachIsFiled { doc /* A measure that stays out of bounds becomes a work item, with nothing private in it. */ @Evidence { source = "S-337"; } }
    requirement versionKept { doc /* Each decision keeps which version of the assistant made it. */ @Evidence { source = "S-337"; } }
    requirement worksInBothPlaces { doc /* It works in compose and on the host alike. */ @Evidence { source = "CLAUDE.md rule 4"; } }

    satisfy inTime by system.assistant;
    satisfy right by system.assistant.reader;
    satisfy loopKeepsPrivate by system.assistant;
    satisfy gatewayKeepsPrivate by system.gateway;
    satisfy nothingPrivateSent by system.assistant.web;
    satisfy secretsUnread by system.assistant.reader;
    satisfy callsCounted by system.gateway;
    satisfy coderShutIn by system.coder;
    satisfy patchNeedsYes by system.coder;
    satisfy waitingToolNeedsYes by system.assistant.toolsThatWait;
    satisfy badNotRemembered by system.memory;
    satisfy survivesRestart by system.assistant;
    satisfy breachIsFiled by system.morphogen.watch;
    satisfy versionKept by system.assistant;
    satisfy worksInBothPlaces by system.morphogen.place;

    // ---- what shows that it does: tests that exist, at the versions this repository pins
    verification lookUpCases {
        doc /* 32 practice questions put to a scratch copy, scored against answers kept outside the repository */
        @Evidence { source = "cases/lookup/run.sh, score.sh"; }
        objective { verify inTime; verify right; }
    }
    verification keysAreHeld { @Evidence { source = "scripts/tests/check_promises.sh"; } objective { verify gatewayKeepsPrivate; } }
    verification coderNetwork { @Evidence { source = "scripts/tests/check_promises.sh"; } objective { verify coderShutIn; } }
    verification privateStaysLocal { @Evidence { source = "Cascode test/recipes_test.exs:57, :133"; } objective { verify loopKeepsPrivate; } }
    verification privateNotSent { @Evidence { source = "Cascode test/recipes_test.exs:90"; } objective { verify nothingPrivateSent; } }
    verification filesDenied { @Evidence { source = "Cascode test/system2_test.exs:196"; } objective { verify secretsUnread; } }
    verification changesScript { @Evidence { source = "scripts/tests/test_scripts.sh"; } objective { verify patchNeedsYes; } }
    verification yesOnThePage { @Evidence { source = "Cascode test/session_test.exs:201"; } objective { verify waitingToolNeedsYes; } }
    verification readBack { @Evidence { source = "Cascode test/session_test.exs:64"; } objective { verify survivesRestart; } }
    verification workItem { @Evidence { source = "Morphogen system/test/work_item_test.exs:162"; } objective { verify breachIsFiled; } }
}
