import { Plugin } from "@opencode/plugin"

const PROVIDER_ID = "openrouter"

function isFree(id: string): boolean {
  return id.endsWith(":free") || id === "openrouter/free"
}

export default Plugin.define({
  id: "npv12.openrouter-free",
  async setup(ctx) {
    await ctx.model.transform((editor) => {
      for (const model of editor.list(PROVIDER_ID)) {
        if (!isFree(model.id)) editor.remove(PROVIDER_ID, model.id)
      }
    })
  },
})
