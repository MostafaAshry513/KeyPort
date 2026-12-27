package app.keyport.ide

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * THE TWO DOCKERFILE MISTAKES THAT ARE EXACT ON THE TEXT: a file that does not begin with `FROM` (or `ARG`), and a last
 * instruction that still ends in the escape character.
 *
 * The shapes that would fool a line-scanner are the tests that matter: a `FROM` inside a heredoc body, a continued
 * instruction, a comment block above the first line, and a lowercase `from`.
 */
class DockerfileDiagnosticsTest {
    @Test fun anInstructionBeforeTheFirstFromIsReported() {
        val d = Diagnostics.checkDockerfile("RUN echo hi\nFROM alpine\n")
        assertEquals(1, d.size)
        assertEquals(0, d.single().line)
        assertEquals(1, d.single().severity)
        assertEquals("dockerfile", d.single().source)
        assertEquals("DOCKER-FIRST", d.single().code)
        assertTrue("the message names the instruction", d.single().message.contains("RUN"))
    }

    @Test fun fromOrArgFirstIsFineInAnyCaseAndBehindComments() {
        assertTrue(Diagnostics.checkDockerfile("FROM alpine\nRUN echo hi\n").isEmpty())
        assertTrue(Diagnostics.checkDockerfile("from alpine\n").isEmpty())
        assertTrue(Diagnostics.checkDockerfile("# a comment\n\n# another\nFROM alpine\n").isEmpty())
        assertTrue(Diagnostics.checkDockerfile("ARG BASE=alpine\nFROM \$BASE\n").isEmpty())
        assertTrue(Diagnostics.checkDockerfile("# syntax=docker/dockerfile:1\nFROM alpine\n").isEmpty())
    }

    @Test fun aFromInsideAHeredocBodyIsContent() {
        // The body is a shell script: reading its FROM line as the file's first instruction would be a false red.
        assertTrue(Diagnostics.checkDockerfile("FROM alpine\nRUN <<EOF\nFROM not-an-instruction\nEOF\n").isEmpty())
        assertTrue(Diagnostics.checkDockerfile("FROM alpine\nRUN <<-'EOF'\n\techo hi\n\tEOF\n").isEmpty())
    }

    @Test fun aContinuedInstructionIsOneInstruction() {
        assertTrue(Diagnostics.checkDockerfile("FROM alpine\nRUN echo a \\\n  && echo b\n").isEmpty())
        // The continued word is not a first instruction, so a body that starts with a continuation is still a RUN.
        val d = Diagnostics.checkDockerfile("RUN echo a \\\n  && echo b\nFROM alpine\n")
        assertEquals(0, d.single().line)
    }

    @Test fun anInstructionThatNeverEndsIsReportedAtItsLastLine() {
        val d = Diagnostics.checkDockerfile("FROM alpine\nRUN echo a \\\n")
        assertEquals(1, d.single().line)
        assertEquals("DOCKER-CONT", d.single().code)
    }

    @Test fun theParserDirectiveChoosesTheEscapeCharacter() {
        // `# escape=\`` makes a backtick continue the line, so the trailing backslash here ends nothing and is not an error.
        assertTrue(Diagnostics.checkDockerfile("# escape=`\nFROM alpine\nRUN echo a \\\n").isEmpty())
        // ... and then an unclosed backtick continuation is the one that is reported.
        assertEquals(2, Diagnostics.checkDockerfile("# escape=`\nFROM alpine\nRUN echo `\n").single().line)
    }

    @Test fun aRealMultiStageDockerfileIsClean() {
        val text = """
            # build
            FROM eclipse-temurin:17 AS build
            WORKDIR /src
            COPY . .
            RUN ./gradlew assembleDebug \
                --no-daemon

            FROM eclipse-temurin:17-jre
            COPY --from=build /src/app/build/outputs/apk/debug/app-debug.apk /app.apk
            ENTRYPOINT ["/system/bin/sh"]
        """.trimIndent()
        assertTrue(Diagnostics.checkDockerfile(text).isEmpty())
    }

    @Test fun theCheckerIsReachedThroughTheScopeTheEditorProduces() {
        assertEquals("dockerfile", Diagnostics.checkerFor("source.dockerfile"))
        assertEquals("dockerfile", Diagnostics.checkerFor("dockerfile"))
        assertEquals(1, Diagnostics.check("RUN x\n", "source.dockerfile").size)
        assertEquals(0, Diagnostics.check("FROM alpine\n", "source.dockerfile").size)
    }
}
